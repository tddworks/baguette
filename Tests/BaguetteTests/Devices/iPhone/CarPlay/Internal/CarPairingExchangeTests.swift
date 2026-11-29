import CryptoKit
import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("CarPairingExchange")
struct CarPairingExchangeTests {
    @Test func `should establish encrypted control when a previously paired iPhone proves its identity`() throws {
        let phone = Curve25519.Signing.PrivateKey()
        let car = Curve25519.Signing.PrivateKey()
        let phoneEphemeral = Curve25519.KeyAgreement.PrivateKey()
        let pairing = CarPairingExchange(identifier: "Baguette", key: car, phones: ["phone": phone.publicKey.rawRepresentation])
        let response = try PairingFields.decode(pairing.verify(PairingFields.encode([
            6: Data([1]), 3: phoneEphemeral.publicKey.rawRepresentation,
        ])))
        #expect(response[6] == Data([2]))
        let carEphemeral = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: #require(response[3]))
        let shared = try phoneEphemeral.sharedSecretFromKeyAgreement(with: carEphemeral)
        let sharedData = shared.withUnsafeBytes { Data($0) }
        let key = hkdf(sharedData, salt: "Pair-Verify-Encrypt-Salt", info: "Pair-Verify-Encrypt-Info")
        let signed = phoneEphemeral.publicKey.rawRepresentation + Data("phone".utf8) + carEphemeral.rawRepresentation
        let plain = PairingFields.encode([1: Data("phone".utf8), 10: try phone.signature(for: signed)])
        let box = try ChaChaPoly.seal(plain, using: SymmetricKey(data: key), nonce: nonce("PV-Msg03"))
        let finish = try PairingFields.decode(pairing.verify(PairingFields.encode([
            6: Data([3]), 5: box.ciphertext + box.tag,
        ])))
        #expect(finish[6] == Data([4]))
        #expect(finish[7] == nil)
        #expect(pairing.sharedSecret == sharedData)
        #expect(pairing.controlKeys?.read == hkdf(sharedData, salt: "Control-Salt", info: "Control-Write-Encryption-Key"))
        #expect(pairing.controlKeys?.write == hkdf(sharedData, salt: "Control-Salt", info: "Control-Read-Encryption-Key"))
    }

    @Test func `should refuse encrypted control when the iPhone has not paired with this car`() throws {
        let pairing = CarPairingExchange(identifier: "Baguette", key: Curve25519.Signing.PrivateKey(), phones: [:])
        let reply = try PairingFields.decode(pairing.verify(PairingFields.encode([6: Data([3]), 5: Data(count: 32)])))
        #expect(reply[7] == Data([2]))
        #expect(pairing.controlKeys == nil)
    }

    @Test func `should begin pairing when the iPhone asks to pair with the car`() throws {
        let pairing = CarPairingExchange(identifier: "Baguette", key: Curve25519.Signing.PrivateKey(), phones: [:])
        let reply = try PairingFields.decode(pairing.setup(PairingFields.encode([6: Data([1]), 0: Data([0])])))
        #expect(reply[6] == Data([2]))
        #expect(reply[2]?.count == 16)
        #expect(reply[3]?.count == 384)
    }

    @Test func `should refuse pairing when the iPhone skips its pairing proof`() throws {
        let pairing = CarPairingExchange(identifier: "Baguette", key: Curve25519.Signing.PrivateKey(), phones: [:])
        let reply = try PairingFields.decode(pairing.setup(PairingFields.encode([6: Data([5]), 5: Data(count: 32)])))
        #expect(reply[7] == Data([2]))
        #expect(pairing.phones.isEmpty)
    }

    @Test func `should remember the iPhone when both sides prove their pairing keys`() throws {
        let url = try #require(Bundle.module.url(forResource: "car-pairing-srp", withExtension: "json", subdirectory: "Fixtures"))
        let values = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
        func value(_ name: String) -> Data {
            let hex = values[name]!
            return Data(stride(from: 0, to: hex.count, by: 2).map { UInt8(hex.dropFirst($0).prefix(2), radix: 16)! })
        }
        let car = Curve25519.Signing.PrivateKey(), phone = Curve25519.Signing.PrivateKey()
        let pairing = CarPairingExchange(identifier: "Baguette", key: car, phones: [:],
            makeSRP: { try CarPairingSRP(salt: value("salt"), secret: value("secret")) })
        _ = try pairing.setup(PairingFields.encode([6: Data([1])]))
        let m4 = try PairingFields.decode(pairing.setup(PairingFields.encode([
            6: Data([3]), 3: value("phonePublicKey"), 4: value("phoneProof"),
        ])))
        #expect(m4[4] == value("proof"))
        let sessionKey = value("sessionKey"), identifier = Data("phone".utf8)
        let signKey = hkdf(sessionKey, salt: "Pair-Setup-Controller-Sign-Salt", info: "Pair-Setup-Controller-Sign-Info")
        let signature = try phone.signature(for: signKey + identifier + phone.publicKey.rawRepresentation)
        let plain = PairingFields.encode([1: identifier, 3: phone.publicKey.rawRepresentation, 10: signature])
        let key = SymmetricKey(data: hkdf(sessionKey, salt: "Pair-Setup-Encrypt-Salt", info: "Pair-Setup-Encrypt-Info"))
        let sealed = try ChaChaPoly.seal(plain, using: key, nonce: nonce("PS-Msg05"))
        let m6 = try PairingFields.decode(pairing.setup(PairingFields.encode([6: Data([5]), 5: sealed.ciphertext + sealed.tag])))
        #expect(m6[6] == Data([6]))
        #expect(m6[7] == nil)
        #expect(pairing.phones["phone"] == phone.publicKey.rawRepresentation)
        let encrypted = try #require(m6[5])
        let box = try ChaChaPoly.SealedBox(nonce: nonce("PS-Msg06"), ciphertext: encrypted.dropLast(16), tag: encrypted.suffix(16))
        let reply = try PairingFields.decode(ChaChaPoly.open(box, using: key))
        #expect(reply[1] == Data("Baguette".utf8))
        #expect(reply[3] == car.publicKey.rawRepresentation)
    }

    private func hkdf(_ secret: Data, salt: String, info: String) -> Data {
        HKDF<SHA512>.deriveKey(inputKeyMaterial: SymmetricKey(data: secret), salt: Data(salt.utf8),
                              info: Data(info.utf8), outputByteCount: 32).withUnsafeBytes { Data($0) }
    }
    private func nonce(_ label: String) throws -> ChaChaPoly.Nonce {
        try ChaChaPoly.Nonce(data: Data(count: 4) + Data(label.utf8))
    }
}
