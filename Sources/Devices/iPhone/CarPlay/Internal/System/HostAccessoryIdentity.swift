import Foundation

/// Resource lookup and bounded file reads; identity selection belongs to the value.
enum HostAccessoryIdentity {
    static func bundledDirectory(executable: URL? = Bundle.main.executableURL) -> URL? {
        guard let executable = executable?.resolvingSymlinksInPath(),
              let bundle = Bundle(url: executable.deletingLastPathComponent()
                .appendingPathComponent("Baguette_Baguette.bundle", isDirectory: true)),
              let folder = bundle.url(forResource: "CarPlayIdentity", withExtension: nil)
        else { return nil }
        guard ["identity.pk8", "certificate.p7b"].allSatisfy({
            FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path)
        }) else { return nil }
        return folder
    }

    static func read(directory: URL?, bundled: URL? = HostAccessoryIdentity.bundledDirectory()) throws -> AccessoryIdentity {
        let directory = try AccessoryIdentity.directory(override: directory, bundled: bundled)
        func read(_ name: String) throws -> Data {
            let file = directory.appendingPathComponent(name)
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard (1...65_000).contains(size) else { throw AccessoryIdentity.IdentityError.invalidCertificate }
            return try Data(contentsOf: file)
        }
        return try AccessoryIdentity(privateKey: read("identity.pk8"), certificate: read("certificate.p7b"))
    }
}
