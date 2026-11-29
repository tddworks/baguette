import Testing
@testable import BaguetteDeviceFamilies

/// The car's CarPlay session, as CarPlay Simulator's connection button
/// names it to Accessibility.
@Suite("CarPlaySession")
struct CarPlaySessionTests {

    @Test func `should read the car's session from its connection button`() {
        #expect(CarPlaySession(buttonDescription: "Disconnected") == .disconnected)
        #expect(CarPlaySession(buttonDescription: "Connecting") == .connecting)
        #expect(CarPlaySession(buttonDescription: "Connected") == .connected)
    }

    @Test func `should not take another button for the connection button`() {
        #expect(CarPlaySession(buttonDescription: "Start Recording") == nil)
        #expect(CarPlaySession(buttonDescription: "") == nil)
    }
}
