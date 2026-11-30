import Foundation
import Mockable

/// A device's CarPlay: showing it on a car. Each family plays it with its
/// own car — a simulator's TVOut screen, or Apple's CarPlay Simulator for a
/// phone on a cable — and nothing outside the family knows which.
/// See docs/features/carplay/design.md.
@Mockable
public protocol CarPlay: Sendable {
    /// A car is attached, as far as the family can tell.
    var isAttached: Bool { get }
    var receivers: [CarPlayReceiver] { get }
    var receiver: CarPlayReceiver? { get }
    var identityDirectory: String? { get }
    func choose(_ receiver: CarPlayReceiver, identityDirectory: String?) throws
    func disconnect() throws

    /// Attaches a car unless one is attached. Never called implicitly when
    /// the caller asked for an attached one only.
    func attach() throws

    /// Attaches a car afresh, whatever `isAttached` says — the caller has
    /// seen what's there and it is no good.
    func reattach() throws

    /// Waits until an attach has settled — the session started, the
    /// dashboard up and drawn. A stream never needs to: the dashboard comes
    /// up on its live picture. A still, a gesture script or a process about
    /// to exit does.
    func settle()

    /// The car's screen and touch: the `carPlay` display plane.
    var display: any Display { get }
}

public extension CarPlay {
    var receivers: [CarPlayReceiver] { [] }
    var receiver: CarPlayReceiver? { nil }
    var identityDirectory: String? { nil }
    func choose(_ receiver: CarPlayReceiver, identityDirectory: String?) throws { throw CarPlayChoiceError.unsupported }
    func disconnect() throws { throw CarPlayChoiceError.unsupported }
    func settle() {}
}
