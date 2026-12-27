import Foundation
import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDevice

/// `baguette privacy` against the devices a test hands it.
@Suite("Privacy command")
struct PrivacyCommandTests {

    /// Takes only the change each test names; anything else throws.
    private func device(_ allow: (MockPrivacy) -> Void = { _ in }) -> any Devices {
        let privacy = MockPrivacy()
        allow(privacy)
        return routeDevices { $0.register(.privacy) { privacy } }
    }

    @Test func `should grant the app the service and say so`() async throws {
        let ran = try await run(
            try PrivacyCommand.Grant.parse(["--udid", "U", "--bundle-id", "a.b", "--service", "photos"]),
            on: device { given($0).grant(.value(.photos), to: .value("a.b")).willReturn() })

        #expect(ran.exit == 0)
        #expect(ran.said == [#"{"action":"grant","bundleId":"a.b","ok":true,"service":"photos"}"#])
    }

    @Test func `should revoke the app's access and say so`() async throws {
        let ran = try await run(
            try PrivacyCommand.Revoke.parse(["--udid", "U", "--bundle-id", "a.b", "--service", "camera"]),
            on: device { given($0).revoke(.value(.camera), from: .value("a.b")).willReturn() })

        #expect(ran.said == [#"{"action":"revoke","bundleId":"a.b","ok":true,"service":"camera"}"#])
    }

    @Test func `should reset the app's access and say so`() async throws {
        let ran = try await run(
            try PrivacyCommand.Reset.parse(["--udid", "U", "--bundle-id", "a.b", "--service", "all"]),
            on: device { given($0).reset(.value(.all), for: .value("a.b")).willReturn() })

        #expect(ran.said == [#"{"action":"reset","bundleId":"a.b","ok":true,"service":"all"}"#])
    }

    @Test func `should refuse a reset that names no app, since simctl would answer ok and reset nothing`() {
        #expect(throws: (any Error).self) {
            try PrivacyCommand.Reset.parse(["--udid", "U", "--service", "photos"])
        }
    }

    @Test func `should say why when the service can't be set`() {
        do {
            _ = try PrivacyCommand.Grant.parse(["--udid", "U", "--bundle-id", "a.b", "--service", "notifications"])
            Issue.record("took notifications")
        } catch {
            #expect(PrivacyCommand.Grant.message(for: error).contains("simctl has no service for them"))
        }
    }

    @Test func `should exit 1 with the reason when the change fails`() async throws {
        let failure = PrivacyError.failed(service: .photos, status: 149, output: "Unable to lookup in current state: Shutdown")
        let ran = try await run(
            try PrivacyCommand.Grant.parse(["--udid", "U", "--bundle-id", "a.b", "--service", "photos"]),
            on: device { given($0).grant(.any, to: .any).willThrow(failure) })

        #expect(ran.exit == 1)
        #expect(ran.said.isEmpty)
        #expect(ran.told == ["privacy grant failed: photos: Unable to lookup in current state: Shutdown"])
    }

    @Test func `should exit 1 on a device whose apps' access can't be set`() async throws {
        let ran = try await run(
            try PrivacyCommand.Grant.parse(["--udid", "U", "--bundle-id", "a.b", "--service", "photos"]),
            on: routeDevices())

        #expect(ran.exit == 1)
        #expect(ran.told == ["iPhone 17 can't do privacy"])
    }

    @Test func `should list the services one to a line`() async throws {
        let ran = try await run(try PrivacyCommand.Services.parse(["--udid", "U"]), on: device())

        #expect(ran.said == PrivacyService.allCases.map(\.rawValue))
    }

    @Test func `should list the services, the actions and what can't be set as JSON`() async throws {
        let ran = try await run(try PrivacyCommand.Services.parse(["--udid", "U", "--json"]), on: device())

        let answer = try JSONSerialization.jsonObject(with: Data(ran.said.joined().utf8)) as? [String: Any]
        #expect(answer?["services"] as? [String] == PrivacyService.allCases.map(\.rawValue))
        #expect(answer?["actions"] as? [String] == ["grant", "revoke", "reset"])
        #expect(answer?["unsupported"] as? [String] == ["notifications"])
    }
}
