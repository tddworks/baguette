import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("HostAccessoryBytes")
struct HostAccessoryBytesTests {
    @Test(.tags(.system), .enabled(if: SystemTests.available && ProcessInfo.processInfo.environment["BAGUETTE_CARPLAY_TEST_PHONE"] != nil),
          .timeLimit(.minutes(1)))
    func `should authenticate Baguette as a car with the selected real iPhone`() throws {
        let env = ProcessInfo.processInfo.environment
        let phone = try #require(env["BAGUETTE_CARPLAY_TEST_PHONE"])
        let directory = URL(fileURLWithPath: try #require(env["BAGUETTE_CARPLAY_IDENTITY_DIR"]))
        let identity = try AccessoryIdentity(privateKey: Data(contentsOf: directory.appendingPathComponent("identity.pk8")),
                                              certificate: Data(contentsOf: directory.appendingPathComponent("certificate.p7b")))
        let connection = AccessoryConnection(identity: identity, bytes: try HostAccessoryBytes())
        defer { connection.close() }
        let start = ProcessInfo.processInfo.systemUptime
        try connection.open(phone: phone, at: 0)
        while connection.state != .authenticated, ProcessInfo.processInfo.systemUptime - start < 30 {
            let now = UInt64((ProcessInfo.processInfo.systemUptime - start) * 1_000)
            for message in try connection.poll(at: now) {
                print(String(format: "[carplay] iPhone accessory message 0x%04x", message.id))
            }
        }
        #expect(connection.state == .authenticated)
    }
}
