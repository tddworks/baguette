import Foundation
import Mockable

/// Where a headset's wearer stands and looks — Device Hub's camera
/// (Free Look, Pan, Orbit, Dolly) on a Vision Pro.
///
/// The headset is sent a whole pose each time, never a change, so the
/// viewpoint remembers the last pose it placed and moves from there. Only a
/// device with a head to move has one.
@Mockable
public protocol Viewpoint: Sendable {
    /// Move the head from where it is now; `false` when the headset was not
    /// told.
    func move(_ move: ViewpointMove) -> Bool
    /// Put the head at `pose`, wherever it was; `false` when the headset was
    /// not told.
    func place(_ pose: HeadPose) -> Bool
}

public extension Ability where Role == any Viewpoint {
    static var viewpoint: Self { .init(name: "viewpoint", needsReady: true) }
}
