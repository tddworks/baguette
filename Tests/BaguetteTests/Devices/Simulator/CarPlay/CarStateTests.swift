import Testing
@testable import BaguetteDeviceFamilies

/// How far a simulator's car has come, as the host sees it — and the one
/// rule it owns: only a car showing CarPlay counts as attached.
@Suite("CarState")
struct CarStateTests {

    @Test func `should count a car as attached while CarPlay's dashboard shows on it`() {
        #expect(CarState.observed(plugged: true, dashboardShowing: { true }).isAttached)
    }

    /// An attach whose process died after plugging the screen in leaves a
    /// powered screen and no dashboard. Counted as attached, that car is
    /// never finished and stays black.
    @Test func `should not count a plugged-in car as attached when no dashboard shows on it`() {
        let state = CarState.observed(plugged: true, dashboardShowing: { false })

        #expect(state == .plugged)
        #expect(!state.isAttached)
    }

    @Test func `should not count a car as attached when its screen is unplugged`() {
        #expect(!CarState.observed(plugged: false, dashboardShowing: { true }).isAttached)
    }

    /// Looking for the dashboard is a round-trip into the guest; an
    /// unplugged screen already answers.
    @Test func `should not look for the dashboard when the car's screen is unplugged`() {
        var looked = false

        _ = CarState.observed(plugged: false, dashboardShowing: { looked = true; return true })

        #expect(!looked)
    }
}
