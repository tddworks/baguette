import CommonCrypto
import CryptoKit
import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("CarReceiverWire")
struct CarReceiverWireTests {
    @Test func `should authenticate the receiving session when the iPhone supplies an ephemeral key`() throws {
        let signingKey = P256.Signing.PrivateKey()
        let identity = try AccessoryIdentity(privateKey: signingKey.derRepresentation, certificate: Data([1, 2, 3]))
        let phone = Curve25519.KeyAgreement.PrivateKey()
        let car = Curve25519.KeyAgreement.PrivateKey()
        let response = try CarSessionAuthentication.answer(Data([1]) + phone.publicKey.rawRepresentation,
                                                          identity: identity, ephemeral: car)
        #expect(response.prefix(32) == car.publicKey.rawRepresentation)
        #expect(response.dropFirst(32).prefix(4) == Data([0, 0, 0, 3]))
        let shared = try phone.sharedSecretFromKeyAgreement(with: car.publicKey).withUnsafeBytes { Data($0) }
        let key = Data(Insecure.SHA1.hash(data: Data("AES-KEY".utf8) + shared).prefix(16))
        let iv = Data(Insecure.SHA1.hash(data: Data("AES-IV".utf8) + shared).prefix(16))
        let encrypted = Data(response.suffix(64))
        let raw = try CarSessionAuthentication.crypt(encrypted, key: key, iv: iv)
        let signature = try P256.Signing.ECDSASignature(rawRepresentation: raw)
        let digest = SHA256.hash(data: car.publicKey.rawRepresentation + phone.publicKey.rawRepresentation)
        #expect(signingKey.publicKey.isValidSignature(signature, for: digest))
    }

    @Test func `should refuse the receiving session when its authentication request is malformed`() throws {
        let identity = try AccessoryIdentity(privateKey: P256.Signing.PrivateKey().derRepresentation, certificate: Data([1]))
        for request in [Data(), Data(count: 33), Data([1]) + Data(count: 31)] {
            #expect(throws: (any Error).self) { try CarSessionAuthentication.answer(request, identity: identity) }
        }
    }

    @Test func `should display the car's picture when its video packet is authenticated`() throws {
        let key = Data(repeating: 4, count: 32), picture = Data([0, 0, 0, 2, 0x65, 1])
        var header = Data(count: 128); header[0] = UInt8(picture.count + 16)
        let box = try ChaChaPoly.seal(picture, using: SymmetricKey(data: key),
                                     nonce: ChaChaPoly.Nonce(data: Data(count: 12)), authenticating: header)
        var packets = try CarVideoPackets(key: key)
        let wire = header + box.ciphertext + box.tag
        #expect(try packets.append(wire.prefix(130)).isEmpty)
        #expect(try packets.append(wire.dropFirst(130)) == [.picture(picture)])
    }

    @Test func `should refuse the car's picture when its video packet has been altered`() throws {
        let key = Data(repeating: 4, count: 32)
        var packets = try CarVideoPackets(key: key)
        var header = Data(count: 128); header[0] = 18
        #expect(throws: (any Error).self) { try packets.append(header + Data(count: 18)) }
    }

    @Test func `should refuse the car's video when its packet exceeds the receiving limit`() throws {
        var packets = try CarVideoPackets(key: Data(count: 32))
        var header = Data(count: 128); header.replaceSubrange(0..<4, with: [0xff, 0xff, 0xff, 0x7f])
        #expect(throws: (any Error).self) { try packets.append(header) }
    }

    @Test func `should describe the car's video when the iPhone supplies its codec configuration`() throws {
        let record = Data([1, 66, 0, 30, 255, 225, 0, 2, 0x67, 1, 1, 0, 2, 0x68, 2])
        for body in [record, Data([0, 0, 0, 23]) + Data("avcC".utf8) + record] {
            var packets = try CarVideoPackets(key: Data(count: 32))
            var header = Data(count: 128); header[0] = UInt8(body.count); header[4] = 1
            #expect(try packets.append(header + body) == [.configuration(record)])
        }
        var packets = try CarVideoPackets(key: Data(count: 32))
        var keepalive = Data(count: 128); keepalive[4] = 2
        #expect(try packets.append(keepalive).isEmpty)
    }

    @Test func `should refuse car video when its configuration or key is incomplete`() throws {
        #expect(throws: (any Error).self) { try CarVideoPackets(key: Data(count: 1)) }
        var packets = try CarVideoPackets(key: Data(count: 32))
        var header = Data(count: 128); header[0] = 1; header[4] = 1
        #expect(throws: (any Error).self) { try packets.append(header + Data([0])) }
        #expect(throws: (any Error).self) { try packets.append(Data()) }
    }

    @Test func `should preserve a control request when its body arrives separately from its headers`() throws {
        var requests = CarControlRequests()
        #expect(try requests.append(Data("POST /pair-setup HTTP/1.1\r\nContent-Length: 3\r\nCSeq: 7\r\n\r\n".utf8)).isEmpty)
        let request = try #require(requests.append(Data([1, 2, 3])).first)
        #expect(request.method == "POST")
        #expect(request.path == "/pair-setup")
        #expect(request.headers["cseq"] == "7")
        #expect(request.body == Data([1, 2, 3]))
    }

    @Test func `should refuse a control request when its body length is ambiguous or excessive`() {
        for header in ["Content-Length: -1", "Content-Length: 99999999", "Content-Length: 1\r\nContent-Length: 2"] {
            var requests = CarControlRequests()
            #expect(throws: (any Error).self) { try requests.append(Data("POST /info RTSP/1.0\r\n\(header)\r\n\r\n".utf8)) }
        }
    }

    @Test func `should recognize the iPhone's acknowledgement of a car control`() throws {
        var requests = CarControlRequests()
        let response = try #require(requests.append(Data("HTTP/1.1 200 OK\r\nCSeq: 2\r\nContent-Length: 0\r\n\r\n".utf8)).first)
        #expect(response.method == "RESPONSE")
        #expect(response.path == "200")
        #expect(response.headers["cseq"] == "2")
    }

    @Test func `should find the car's USB network when several iPhones are connected`() {
        let other: [String: Any] = ["USB Serial Number": "other", "IORegistryEntryChildren": [
            ["IOClass": "AppleUSBNCM11Data", "IORegistryEntryChildren": [["BSD Name": "en8"]]],
        ]]
        let phone: [String: Any] = ["USB Serial Number": "00008110000E68C91E22801E", "IORegistryEntryChildren": [
            ["IOClass": "AppleUSBNCM11Data", "IORegistryEntryChildren": [["BSD Name": "en9"]]],
            ["IOClass": "AppleUSBEthernetHostAQM", "IORegistryEntryChildren": [["BSD Name": "en10"]]],
        ]]
        #expect(CarUSBNetwork.interfaces(in: [other, phone], phone: "00008110-000E68C91E22801E") == ["en9"])
        #expect(CarUSBNetwork.interfaces(in: [other], phone: "missing").isEmpty)
    }
}
