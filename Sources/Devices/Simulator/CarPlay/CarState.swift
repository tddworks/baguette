import Foundation

/// How far a simulator's car has come, as the host sees it: its screen
/// plugged in or not, and CarPlay's dashboard showing on it or not.
///
/// The one rule it owns is what counts as attached. A powered screen alone
/// is not a car: an attach whose process died after plugging the screen in
/// leaves exactly that, and taken for a car it would never be finished.
/// See docs/features/carplay/design.md.
enum CarState: Equatable, Sendable {
    case unplugged
    /// Plugged in with no dashboard: an attach still coming up, or one
    /// that never finished.
    case plugged
    /// CarPlay's dashboard shows on the car.
    case showing

    /// Looks for the dashboard only on a plugged-in screen — the look is a
    /// round-trip into the guest, and an unplugged screen already answers.
    static func observed(plugged: Bool, dashboardShowing: () -> Bool) -> CarState {
        guard plugged else { return .unplugged }
        return dashboardShowing() ? .showing : .plugged
    }

    var isAttached: Bool { self == .showing }
}
