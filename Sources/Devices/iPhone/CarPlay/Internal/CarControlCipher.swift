import CryptoKit
import Foundation

/// CarPlay's encrypted control records. Authentication failure poisons the
/// channel: neither replaying nor skipping a failed record can recover it.
struct CarControlCipher {
    enum Invalid: Error { case key, frame, closed }
    private let readKey: SymmetricKey
    private let writeKey: SymmetricKey
    private var incoming = Data()
    private var readCounter: UInt64 = 0
    private var writeCounter: UInt64 = 0
    private var closed = false

    init(readKey: Data, writeKey: Data) throws {
        guard readKey.count == 32, writeKey.count == 32 else { throw Invalid.key }
        self.readKey = SymmetricKey(data: readKey); self.writeKey = SymmetricKey(data: writeKey)
    }

    mutating func seal(_ plain: Data) throws -> Data {
        guard !closed else { throw Invalid.closed }
        var result = Data()
        var offset = 0
        repeat {
            let chunk = Data(plain.dropFirst(offset).prefix(16_384))
            let header = Data([UInt8(chunk.count & 255), UInt8(chunk.count >> 8)])
            let sealed = try ChaChaPoly.seal(chunk, using: writeKey, nonce: Self.nonce(writeCounter), authenticating: header)
            result.append(header); result.append(sealed.ciphertext); result.append(sealed.tag)
            guard writeCounter != .max else { closed = true; throw Invalid.closed }
            writeCounter += 1; offset += chunk.count
        } while offset < plain.count
        return result
    }

    mutating func open(_ wire: Data) throws -> Data {
        guard !closed else { throw Invalid.closed }
        do {
            guard incoming.count + wire.count <= 4_194_304 else { throw Invalid.frame }
            incoming.append(wire)
            var result = Data()
            while incoming.count >= 2 {
                let head = Array(incoming.prefix(2))
                let size = Int(head[0]) | Int(head[1]) << 8
                guard size <= 16_384 else { throw Invalid.frame }
                guard incoming.count >= size + 18 else { break }
                let frame = Data(incoming.prefix(size + 18)); incoming.removeFirst(size + 18)
                let box = try ChaChaPoly.SealedBox(nonce: Self.nonce(readCounter),
                    ciphertext: frame.dropFirst(2).prefix(size), tag: frame.suffix(16))
                result.append(try ChaChaPoly.open(box, using: readKey, authenticating: frame.prefix(2)))
                guard readCounter != .max else { throw Invalid.closed }
                readCounter += 1
            }
            return result
        } catch { closed = true; incoming.removeAll(); throw error }
    }

    static func nonce(_ counter: UInt64) throws -> ChaChaPoly.Nonce {
        var bytes = Data(count: 4)
        bytes.append(contentsOf: (0..<8).map { UInt8(truncatingIfNeeded: counter >> ($0 * 8)) })
        return try ChaChaPoly.Nonce(data: bytes)
    }
}
