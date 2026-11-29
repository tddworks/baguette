import CryptoKit
import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("AccessoryIdentity")
struct AccessoryIdentityTests {
    @Test func `should use the bundled identity when no accessory identity folder is chosen`() throws {
        let bundled = URL(fileURLWithPath: "/resources/CarPlayIdentity")
        #expect(try AccessoryIdentity.directory(override: nil, bundled: bundled) == bundled)
    }

    @Test func `should use the chosen identity when a bundled identity is also available`() throws {
        let chosen = URL(fileURLWithPath: "/custom")
        #expect(try AccessoryIdentity.directory(override: chosen,
                    bundled: URL(fileURLWithPath: "/resources/CarPlayIdentity")) == chosen)
    }

    @Test func `should refuse native CarPlay when no accessory identity is available`() {
        #expect(throws: NativeCarPlayError.identityDirectoryMissing) {
            try AccessoryIdentity.directory(override: nil, bundled: nil)
        }
    }

    @Test func `should prove the car's identity when the iPhone presents an authentication challenge`() throws {
        let key = P256.Signing.PrivateKey()
        let certificate = Data([0x30, 0x03, 0x02, 0x01, 0x01])
        let identity = try AccessoryIdentity(privateKey: key.derRepresentation, certificate: certificate)
        let digest = SHA256.hash(data: Data("car authentication".utf8))
        let challenge = Data(digest)
        let signature = try P256.Signing.ECDSASignature(rawRepresentation: identity.proof(for: challenge))
        #expect(key.publicKey.isValidSignature(signature, for: digest))
        #expect(identity.certificate == certificate)
    }

    @Test func `should refuse the car's identity when its private key is malformed`() {
        #expect(throws: (any Error).self) {
            try AccessoryIdentity(privateKey: Data([0]), certificate: Data([1]))
        }
    }

    @Test func `should refuse the car's identity when its certificate is empty`() {
        #expect(throws: (any Error).self) {
            try AccessoryIdentity(privateKey: P256.Signing.PrivateKey().derRepresentation, certificate: Data())
        }
    }

    @Test func `should refuse an authentication challenge when it is empty or too large`() throws {
        let identity = try AccessoryIdentity(privateKey: P256.Signing.PrivateKey().derRepresentation,
                                             certificate: Data([1]))
        for count in [0, 31, 33, 129] {
            #expect(throws: (any Error).self) { try identity.proof(for: Data(repeating: 0, count: count)) }
        }
    }
}
