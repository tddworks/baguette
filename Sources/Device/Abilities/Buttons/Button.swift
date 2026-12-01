import Foundation
import Mockable

/// A control the user presses: a side button on a phone's body, a watch's
/// crown, a key on an Apple TV's remote, a toolbar button that goes Home.
/// Its name is what the user pressed on the wire; pressing it is the
/// button's own business — each device's buttons know how they reach it.
@Mockable
public protocol Button: Sendable {
    /// The name the wire presses it by: `power`, `volume-up`, `back`.
    var name: String { get }

    /// Where the user finds it.
    var placement: Placement { get }

    /// Press it, hold it for `hold`, let it go. `true` when the press and
    /// the release both reached the device.
    func press(holding hold: Hold) -> Bool
}

/// Where the user finds a button: on the device's body (drawn on its
/// bezel), on its remote, or in the page's toolbar (one the device offers
/// but doesn't draw, like Home on a Face ID iPhone).
public enum Placement: String, Sendable, Equatable {
    case body, remote, toolbar
}
