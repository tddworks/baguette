import CryptoKit
import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("HostAccessoryIdentity")
struct HostAccessoryIdentityTests {
    @Test func `should find the bundled identity when SwiftPM packages it inside a Mac resource bundle`() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appendingPathComponent("Baguette_Baguette.bundle/Contents/Resources/CarPlayIdentity")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data([1]).write(to: folder.appendingPathComponent("identity.pk8"))
        try Data([2]).write(to: folder.appendingPathComponent("certificate.p7b"))
        let executable = root.appendingPathComponent("Baguette")
        #expect(HostAccessoryIdentity.bundledDirectory(executable: executable)?.standardizedFileURL == folder.standardizedFileURL)
    }

    @Test func `should authenticate with the bundled identity when no custom folder is chosen`() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = P256.Signing.PrivateKey()
        try key.derRepresentation.write(to: folder.appendingPathComponent("identity.pk8"))
        let certificate = Data([0x30, 0x03, 0x02, 0x01, 0x01])
        try certificate.write(to: folder.appendingPathComponent("certificate.p7b"))
        let identity = try HostAccessoryIdentity.read(directory: nil, bundled: folder)
        let digest = SHA256.hash(data: Data("bundled car".utf8))
        let signature = try P256.Signing.ECDSASignature(rawRepresentation: identity.proof(for: Data(digest)))
        #expect(key.publicKey.isValidSignature(signature, for: digest))
        #expect(identity.certificate == certificate)
    }

    @Test func `should refuse a missing custom identity when a bundled identity is available`() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(throws: (any Error).self) {
            try HostAccessoryIdentity.read(directory: missing, bundled: URL(fileURLWithPath: "/bundled"))
        }
    }
}
