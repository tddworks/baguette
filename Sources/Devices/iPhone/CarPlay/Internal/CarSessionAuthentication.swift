import CommonCrypto
import CryptoKit
import Foundation

/// MFiSAP binds the encrypted receiving session to the same accessory
/// identity the iPhone authenticated over iAP2.
enum CarSessionAuthentication {
    enum Invalid: Error { case request, cipher }
    static func answer(_ request: Data, identity: AccessoryIdentity,
                       ephemeral: Curve25519.KeyAgreement.PrivateKey = .init()) throws -> Data {
        guard request.count == 33, request.first == 1 else { throw Invalid.request }
        let peer = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: request.dropFirst())
        let shared = try ephemeral.sharedSecretFromKeyAgreement(with: peer).withUnsafeBytes { Data($0) }
        let publicKey = ephemeral.publicKey.rawRepresentation
        let digest = Data(SHA256.hash(data: publicKey + peer.rawRepresentation))
        let key = Data(Insecure.SHA1.hash(data: Data("AES-KEY".utf8) + shared).prefix(16))
        let iv = Data(Insecure.SHA1.hash(data: Data("AES-IV".utf8) + shared).prefix(16))
        let signature = try crypt(identity.proof(for: digest), key: key, iv: iv)
        func length(_ count: Int) -> Data {
            Data((0..<4).reversed().map { UInt8(truncatingIfNeeded: count >> ($0 * 8)) })
        }
        return publicKey + length(identity.certificate.count) + identity.certificate + length(signature.count) + signature
    }

    static func crypt(_ input: Data, key: Data, iv: Data) throws -> Data {
        guard key.count == 16, iv.count == 16 else { throw Invalid.cipher }
        var cipher: CCCryptorRef?
        let status = key.withUnsafeBytes { keyBytes in iv.withUnsafeBytes { ivBytes in
            CCCryptorCreateWithMode(CCOperation(kCCEncrypt), CCMode(kCCModeCTR), CCAlgorithm(kCCAlgorithmAES),
                CCPadding(ccNoPadding), ivBytes.baseAddress, keyBytes.baseAddress, key.count, nil, 0, 0,
                CCModeOptions(kCCModeOptionCTR_BE), &cipher)
        } }
        guard status == kCCSuccess, let cipher else { throw Invalid.cipher }
        defer { CCCryptorRelease(cipher) }
        var output = Data(count: input.count)
        var moved = 0
        let result = input.withUnsafeBytes { source in output.withUnsafeMutableBytes { destination in
            CCCryptorUpdate(cipher, source.baseAddress, input.count, destination.baseAddress, destination.count, &moved)
        } }
        guard result == kCCSuccess, moved == input.count else { throw Invalid.cipher }
        return output
    }
}
