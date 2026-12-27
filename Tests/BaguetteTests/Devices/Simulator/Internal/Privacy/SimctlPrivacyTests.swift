import Foundation
import Mockable
import Testing
@testable import BaguetteDevice
@testable import BaguetteDeviceFamilies

/// What `simctl privacy` is asked for each change, with the spawn mocked.
@Suite("SimctlPrivacy")
struct SimctlPrivacyTests {

    final class Asked: @unchecked Sendable {
        var arguments: [[String]] = []
    }

    /// Fails, saying `output`, when asked about the service `failingOn`.
    private func privacy(failingOn: String? = nil, output: String = "", deviceSetPath: String? = nil) -> (SimctlPrivacy, Asked) {
        let subprocess = MockSubprocess()
        let asked = Asked()
        given(subprocess).run(executable: .any, arguments: .any, onBytes: .any, onExit: .any)
            .willProduce { _, arguments, onBytes, onExit in
                asked.arguments.append(arguments)
                let fails = failingOn.map(arguments.contains) ?? false
                if fails { onBytes(Data(output.utf8)) }
                onExit(fails ? 1 : 0)
            }
        return (SimctlPrivacy(udid: "U", deviceSetPath: deviceSetPath, subprocess: subprocess), asked)
    }

    @Test func `should grant an app a service`() async throws {
        let (privacy, asked) = privacy()
        try await privacy.grant(.photos, to: "com.example.app")
        #expect(asked.arguments == [["simctl", "privacy", "U", "grant", "photos", "com.example.app"]])
    }

    @Test func `should revoke an app's access to a service`() async throws {
        let (privacy, asked) = privacy()
        try await privacy.revoke(.camera, from: "com.example.app")
        #expect(asked.arguments == [["simctl", "privacy", "U", "revoke", "camera", "com.example.app"]])
    }

    @Test func `should change each service in turn when all are granted or revoked, since simctl's own all changes only location`() async throws {
        let (privacy, asked) = privacy()
        try await privacy.grant(.all, to: "a.b")
        #expect(asked.arguments.map { $0[4] } == PrivacyService.all.members.map(\.rawValue))
        #expect(asked.arguments.allSatisfy { $0[3] == "grant" && $0[5] == "a.b" })

        asked.arguments = []
        try await privacy.revoke(.all, from: "a.b")
        #expect(asked.arguments.map { $0[4] } == PrivacyService.all.members.map(\.rawValue))
        #expect(asked.arguments.allSatisfy { $0[3] == "revoke" })
    }

    @Test func `should reset one app's access`() async throws {
        let (privacy, asked) = privacy()
        try await privacy.reset(.all, for: "a.b")
        #expect(asked.arguments == [["simctl", "privacy", "U", "reset", "all", "a.b"]])
    }

    @Test func `should change access inside the device's custom device set when it lives in one`() async throws {
        let (privacy, asked) = privacy(deviceSetPath: "/custom set")
        try await privacy.grant(.photos, to: "a.b")
        #expect(asked.arguments == [["simctl", "--set", "/custom set", "privacy", "U", "grant", "photos", "a.b"]])
    }

    @Test func `should name the service that failed and stop there when one of all can't be changed`() async {
        let (privacy, asked) = privacy(failingOn: "contacts", output: "nope")
        await #expect(throws: PrivacyError.failed(service: .contacts, status: 1, output: "nope")) {
            try await privacy.grant(.all, to: "a.b")
        }
        #expect(asked.arguments.map { $0[4] } == ["calendar", "camera", "contacts"])
    }

    @Test func `should pass on why simctl couldn't be started`() async {
        struct Missing: Error {}
        let subprocess = MockSubprocess()
        given(subprocess).run(executable: .any, arguments: .any, onBytes: .any, onExit: .any).willThrow(Missing())
        await #expect(throws: Missing.self) {
            try await SimctlPrivacy(udid: "U", subprocess: subprocess).reset(.photos, for: "a.b")
        }
    }
}
