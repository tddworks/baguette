import CryptoKit
import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("CarPairing")
struct CarPairingTests {
    @Test func `should preserve pairing details when a public key needs several fragments`() throws {
        let fields: [UInt8: Data] = [6: Data([2]), 3: Data(repeating: 0x42, count: 384), 2: Data(repeating: 3, count: 16)]
        #expect(try PairingFields.decode(PairingFields.encode(fields)) == fields)
    }

    @Test func `should refuse pairing details when a fragment is incomplete or ambiguous`() {
        for bytes in [Data([3]), Data([3, 2, 1]), Data([6, 1, 1, 6, 1, 3])] {
            #expect(throws: (any Error).self) { try PairingFields.decode(bytes) }
        }
    }

    @Test func `should keep the car's control messages private when paired with the iPhone`() throws {
        let key = Data(repeating: 7, count: 32)
        var cipher = try CarControlCipher(readKey: key, writeKey: key)
        let message = Data("GET /info RTSP/1.0\r\n\r\n".utf8)
        let wire = try cipher.seal(message)
        let header = Data(wire.prefix(2))
        #expect(header == Data([UInt8(message.count), 0]))
        let box = try ChaChaPoly.SealedBox(nonce: ChaChaPoly.Nonce(data: Data(count: 12)),
                                          ciphertext: wire.dropFirst(2).dropLast(16), tag: wire.suffix(16))
        #expect(try ChaChaPoly.open(box, using: SymmetricKey(data: key), authenticating: header) == message)
    }

    @Test func `should recover the iPhone's control message when its encrypted frame arrives in pieces`() throws {
        let key = Data(repeating: 8, count: 32)
        var phone = try CarControlCipher(readKey: key, writeKey: key)
        var car = try CarControlCipher(readKey: key, writeKey: key)
        let message = Data(repeating: 0x41, count: 20_000)
        let wire = try phone.seal(message)
        var plain = Data()
        for byte in wire { plain.append(try car.open(Data([byte]))) }
        #expect(plain == message)
    }

    @Test func `should close the car's encrypted control channel when a message is altered`() throws {
        let key = Data(repeating: 9, count: 32)
        var phone = try CarControlCipher(readKey: key, writeKey: key)
        var car = try CarControlCipher(readKey: key, writeKey: key)
        let good = try phone.seal(Data([1, 2, 3]))
        var bad = good; bad[3] ^= 1
        #expect(throws: (any Error).self) { try car.open(bad) }
        #expect(throws: (any Error).self) { try car.open(good) }
    }

    @Test func `should refuse oversized encrypted control frames before buffering their bodies`() throws {
        var car = try CarControlCipher(readKey: Data(count: 32), writeKey: Data(count: 32))
        #expect(throws: (any Error).self) { try car.open(Data([0xff, 0xff])) }
    }
}
