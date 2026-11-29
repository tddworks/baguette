import BaguetteDevice
import CryptoKit
import Foundation

/// The phone's CarPlay screen: 128-byte headers and authenticated AVCC frames.
/// Configuration packets are cleartext; each picture authenticates its header.
struct CarVideoPackets {
    enum Event: Equatable { case configuration(Data), picture(Data) }
    enum Invalid: Error { case key, length, configuration, closed }
    private let key: SymmetricKey
    private var incoming = Data()
    private var counter: UInt64 = 0
    private var closed = false
    init(key: Data) throws {
        guard key.count == 32 else { throw Invalid.key }; self.key = SymmetricKey(data: key)
    }
    mutating func append(_ bytes: Data) throws -> [Event] {
        guard !closed else { throw Invalid.closed }
        do {
            guard incoming.count + bytes.count <= 8_388_736 else { throw Invalid.length }
            incoming.append(bytes)
            var events: [Event] = []
            while incoming.count >= 128 {
                let header = Data(incoming.prefix(128)), h = Array(header)
                let size = Int(h[0]) | Int(h[1]) << 8 | Int(h[2]) << 16 | Int(h[3]) << 24
                guard size <= 8_388_608 else { throw Invalid.length }
                guard incoming.count >= size + 128 else { break }
                let body = Data(incoming.dropFirst(128).prefix(size)); incoming.removeFirst(size + 128)
                switch h[4] {
                case 0:
                    guard body.count >= 16 else { throw Invalid.length }
                    let box = try ChaChaPoly.SealedBox(nonce: CarControlCipher.nonce(counter),
                                                       ciphertext: body.dropLast(16), tag: body.suffix(16))
                    let plain = try ChaChaPoly.open(box, using: key, authenticating: header)
                    guard counter != .max else { throw Invalid.closed }
                    counter += 1; events.append(.picture(plain))
                case 1:
                    let record: Data
                    if let marker = body.range(of: Data("avcC".utf8)) { record = Data(body[marker.upperBound...]) }
                    else { record = body }
                    guard AVCCParameterSets.parse(avcC: record) != nil else { throw Invalid.configuration }
                    events.append(.configuration(record))
                default: break
                }
            }
            return events
        } catch { closed = true; incoming.removeAll(); throw error }
    }
}
