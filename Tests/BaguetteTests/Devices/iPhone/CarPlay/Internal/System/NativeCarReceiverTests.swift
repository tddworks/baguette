import Foundation
import IOSurface
import Testing
@testable import BaguetteDeviceFamilies

@Suite("NativeCarReceiver")
struct NativeCarReceiverTests {
    @Test(.tags(.system), .enabled(if: SystemTests.available && ProcessInfo.processInfo.environment["BAGUETTE_CARPLAY_TEST_VIDEO"] == "1"),
          .timeLimit(.minutes(1)))
    func `should receive a CarPlay picture from the selected real iPhone`() throws {
        let env = ProcessInfo.processInfo.environment
        let phone = try #require(env["BAGUETTE_CARPLAY_TEST_PHONE"])
        let directory = URL(fileURLWithPath: try #require(env["BAGUETTE_CARPLAY_IDENTITY_DIR"]))
        let identity = try AccessoryIdentity(privateKey: Data(contentsOf: directory.appendingPathComponent("identity.pk8")),
                                              certificate: Data(contentsOf: directory.appendingPathComponent("certificate.p7b")))
        let receiver = try NativeCarReceiver(phone: phone, identity: identity)
        defer { receiver.stop() }
        let first = DispatchSemaphore(value: 0)
        try receiver.start { surface in
            if IOSurfaceGetWidth(surface) == 1280, IOSurfaceGetHeight(surface) == 720 { first.signal() }
        }
        #expect(first.wait(timeout: .now() + 30) == .success)
    }
}
