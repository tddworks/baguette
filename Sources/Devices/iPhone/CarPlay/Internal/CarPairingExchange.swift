import CryptoKit
import Foundation

/// One control connection's HAP pairing conversation. Long-term phone keys
/// are remembered only after both SRP and the phone's signature are verified.
final class CarPairingExchange {
    struct ControlKeys { let read: Data; let write: Data }
    private let identifier: Data
    private let key: Curve25519.Signing.PrivateKey
    private let makeSRP: () throws -> CarPairingSRP
    private var srp: CarPairingSRP?
    private var setupKey: Data?
    private var ephemeral: Curve25519.KeyAgreement.PrivateKey?
    private var peerEphemeral: Data?
    private var pendingShared: Data?
    private(set) var phones: [String: Data]
    private(set) var sharedSecret: Data?
    private(set) var controlKeys: ControlKeys?

    init(identifier: String, key: Curve25519.Signing.PrivateKey, phones: [String: Data],
         makeSRP: @escaping () throws -> CarPairingSRP = { try CarPairingSRP() }) {
        self.identifier = Data(identifier.utf8); self.key = key; self.phones = phones; self.makeSRP = makeSRP
    }

    func setup(_ body: Data) throws -> Data {
        let fields = try PairingFields.decode(body)
        let state = fields[6]?.first ?? 0
        do {
            switch state {
            case 1:
                setupKey = nil; srp = try makeSRP()
                return PairingFields.encode([6: Data([2]), 2: srp!.salt, 3: srp!.publicKey])
            case 3:
                guard let srp, let publicKey = fields[3], let proof = fields[4] else { throw Refusal.proof }
                let result = try srp.verify(publicKey: publicKey, proof: proof)
                setupKey = result.sessionKey
                self.srp = nil
                return PairingFields.encode([6: Data([4]), 4: result.proof])
            case 5:
                guard let setupKey, let encrypted = fields[5] else { throw Refusal.proof }
                let encryption = CarPairingCrypto.derive(setupKey, salt: "Pair-Setup-Encrypt-Salt", info: "Pair-Setup-Encrypt-Info")
                let peer = try PairingFields.decode(CarPairingCrypto.open(encrypted, key: encryption, label: "PS-Msg05"))
                guard let id = peer[1], !id.isEmpty, let name = String(data: id, encoding: .utf8),
                      let publicKey = peer[3], let signature = peer[10] else { throw Refusal.proof }
                let signing = CarPairingCrypto.derive(setupKey, salt: "Pair-Setup-Controller-Sign-Salt", info: "Pair-Setup-Controller-Sign-Info")
                let phone = try Curve25519.Signing.PublicKey(rawRepresentation: publicKey)
                guard phone.isValidSignature(signature, for: signing + id + publicKey) else { throw Refusal.proof }
                let ourSigning = CarPairingCrypto.derive(setupKey, salt: "Pair-Setup-Accessory-Sign-Salt", info: "Pair-Setup-Accessory-Sign-Info")
                let ourPublicKey = key.publicKey.rawRepresentation
                let response = PairingFields.encode([1: identifier, 3: ourPublicKey,
                    10: try key.signature(for: ourSigning + identifier + ourPublicKey)])
                let sealed = try CarPairingCrypto.seal(response, key: encryption, label: "PS-Msg06")
                phones[name] = publicKey
                self.setupKey = nil
                return PairingFields.encode([6: Data([6]), 5: sealed])
            default: throw Refusal.state
            }
        } catch {
            srp = nil; setupKey = nil
            return failure(after: state)
        }
    }

    func verify(_ body: Data) throws -> Data {
        let fields = try PairingFields.decode(body)
        let state = fields[6]?.first ?? 0
        do {
            switch state {
            case 1:
                sharedSecret = nil; controlKeys = nil
                guard let peer = fields[3] else { throw Refusal.proof }
                let phone = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: peer)
                let ephemeral = Curve25519.KeyAgreement.PrivateKey()
                let shared = try ephemeral.sharedSecretFromKeyAgreement(with: phone).withUnsafeBytes { Data($0) }
                let encryption = CarPairingCrypto.derive(shared, salt: "Pair-Verify-Encrypt-Salt", info: "Pair-Verify-Encrypt-Info")
                let publicKey = ephemeral.publicKey.rawRepresentation
                let signed = try key.signature(for: publicKey + identifier + peer)
                let response = PairingFields.encode([1: identifier, 10: signed])
                self.ephemeral = ephemeral; peerEphemeral = peer; pendingShared = shared
                return PairingFields.encode([6: Data([2]), 3: publicKey,
                    5: try CarPairingCrypto.seal(response, key: encryption, label: "PV-Msg02")])
            case 3:
                guard let shared = pendingShared, let ephemeral, let peerEphemeral, let encrypted = fields[5] else { throw Refusal.proof }
                let encryption = CarPairingCrypto.derive(shared, salt: "Pair-Verify-Encrypt-Salt", info: "Pair-Verify-Encrypt-Info")
                let peer = try PairingFields.decode(CarPairingCrypto.open(encrypted, key: encryption, label: "PV-Msg03"))
                guard let id = peer[1], let name = String(data: id, encoding: .utf8), let known = phones[name],
                      let signature = peer[10] else { throw Refusal.proof }
                let phone = try Curve25519.Signing.PublicKey(rawRepresentation: known)
                guard phone.isValidSignature(signature, for: peerEphemeral + id + ephemeral.publicKey.rawRepresentation)
                else { throw Refusal.proof }
                sharedSecret = shared
                controlKeys = ControlKeys(
                    read: CarPairingCrypto.derive(shared, salt: "Control-Salt", info: "Control-Write-Encryption-Key"),
                    write: CarPairingCrypto.derive(shared, salt: "Control-Salt", info: "Control-Read-Encryption-Key"))
                pendingShared = nil; self.ephemeral = nil; self.peerEphemeral = nil
                return PairingFields.encode([6: Data([4])])
            default: throw Refusal.state
            }
        } catch {
            pendingShared = nil; ephemeral = nil; peerEphemeral = nil; sharedSecret = nil; controlKeys = nil
            return failure(after: state)
        }
    }

    private enum Refusal: Error { case state, proof }
    private func failure(after state: UInt8) -> Data {
        PairingFields.encode([6: Data([state == 255 ? 0 : state &+ 1]), 7: Data([2])])
    }
}

enum CarPairingCrypto {
    static func derive(_ secret: Data, salt: String, info: String) -> Data {
        HKDF<SHA512>.deriveKey(inputKeyMaterial: SymmetricKey(data: secret), salt: Data(salt.utf8),
                              info: Data(info.utf8), outputByteCount: 32).withUnsafeBytes { Data($0) }
    }
    static func seal(_ plain: Data, key: Data, label: String) throws -> Data {
        let box = try ChaChaPoly.seal(plain, using: SymmetricKey(data: key),
                                     nonce: ChaChaPoly.Nonce(data: Data(count: 4) + Data(label.utf8)))
        return box.ciphertext + box.tag
    }
    static func open(_ encrypted: Data, key: Data, label: String) throws -> Data {
        let box = try ChaChaPoly.SealedBox(nonce: ChaChaPoly.Nonce(data: Data(count: 4) + Data(label.utf8)),
                                          ciphertext: encrypted.dropLast(16), tag: encrypted.suffix(16))
        return try ChaChaPoly.open(box, using: SymmetricKey(data: key))
    }
}
