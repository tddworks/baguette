import Foundation
import Mockable

/// A hand on a screen: several fingers down at once, each its own from
/// down to up — what IOKit's digitizer calls a hand, holding a finger per
/// contact. Only a screen that can put several fingers down plays it: a
/// touch that is also a hand registers it (`Abilities.input`); a device
/// without one refuses `fingers` by name. Coordinates are device points,
/// in the size each call carries.
@Mockable
public protocol Hand: Sendable {
    /// Put the fingers down at `from`, move them together to `to` (a point
    /// each, in order) over `duration` seconds, and lift them there.
    func fingers(from: [Point], to: [Point], size: Size, duration: Double) -> Bool
}

public extension Ability where Role == any Hand {
    static var hand: Self { .init(name: "hand", needsReady: true) }
}
