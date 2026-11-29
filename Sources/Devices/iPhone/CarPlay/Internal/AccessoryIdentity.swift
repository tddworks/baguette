import CryptoKit
import Foundation
import Security

/// The car's bundled or custom identity. The iPhone supplies a SHA-256 digest;
/// signing it as a message would hash twice and fail authentication.
struct AccessoryIdentity: Sendable {
    let certificate: Data
    private let key: P256.Signing.PrivateKey

    static func directory(override: URL?, bundled: URL?) throws -> URL {
        guard let directory = override ?? bundled else { throw NativeCarPlayError.identityDirectoryMissing }
        return directory
    }

    init(privateKey: Data, certificate: Data) throws {
        guard !certificate.isEmpty, certificate.count <= 65_000 else { throw IdentityError.invalidCertificate }
        key = try P256.Signing.PrivateKey(derRepresentation: privateKey)
        self.certificate = certificate
    }

    func proof(for digest: Data) throws -> Data {
        guard digest.count == 32 else { throw IdentityError.invalidChallenge }
        var error: Unmanaged<CFError>?
        guard let signingKey = SecKeyCreateWithData(key.x963Representation as CFData, [
            kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeyClass: kSecAttrKeyClassPrivate,
        ] as CFDictionary, &error),
        let signature = SecKeyCreateSignature(signingKey, .ecdsaSignatureDigestX962SHA256,
                                              digest as CFData, &error) as Data? else {
            throw IdentityError.signingFailed
        }
        return try P256.Signing.ECDSASignature(derRepresentation: signature).rawRepresentation
    }

    enum IdentityError: Error { case invalidCertificate, invalidChallenge, signingFailed }
}
