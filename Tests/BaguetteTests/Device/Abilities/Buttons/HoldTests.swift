import Testing
@testable import BaguetteDevice

@Suite("Hold")
struct HoldTests {
    @Test func `should hold a tap for 100 ms when no duration is asked`() {
        #expect(Hold.tap.microseconds == 100_000)
        #expect(Hold(seconds: 0).microseconds == 100_000)
    }

    @Test func `should hold a press for the seconds asked`() {
        #expect(Hold(seconds: 0.5).microseconds == 500_000)
    }

    @Test func `should hold a press at least 20 ms so the device registers it`() {
        #expect(Hold(seconds: 0.001).microseconds == 20_000)
    }
}
