import Foundation

/// User-supplied files only; neither key material nor paths are logged.
enum HostAccessoryIdentity {
    static func read(directory: URL) throws -> AccessoryIdentity {
        func read(_ name: String) throws -> Data {
            let file = directory.appendingPathComponent(name)
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard (1...65_000).contains(size) else { throw AccessoryIdentity.IdentityError.invalidCertificate }
            return try Data(contentsOf: file)
        }
        return try AccessoryIdentity(privateKey: read("identity.pk8"), certificate: read("certificate.p7b"))
    }
}
