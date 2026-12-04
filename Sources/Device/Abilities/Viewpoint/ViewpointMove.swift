import Foundation

/// One of Device Hub's camera controls, in degrees and metres: what it does
/// to the head's pose. Pixels never reach it — how far a drag goes is
/// `ViewpointDrag`'s.
public enum ViewpointMove: Equatable, Sendable {
    /// Free Look: turn the head in place.
    case look(yaw: Double, pitch: Double)
    /// Pan: slide along the head's own right and up.
    case pan(right: Double, up: Double)
    /// Orbit: circle the point ahead, still facing it.
    case orbit(yaw: Double, pitch: Double)
    /// Dolly: step along the way the head faces.
    case dolly(forward: Double)
    /// Back to the default view.
    case reset

    /// The pose this move leaves `pose` at.
    public func applied(to pose: HeadPose) -> HeadPose {
        switch self {
        case .look(let yaw, let pitch): pose.looked(yaw: yaw, pitch: pitch)
        case .pan(let right, let up): pose.panned(right: right, up: up)
        case .orbit(let yaw, let pitch): pose.orbited(yaw: yaw, pitch: pitch)
        case .dolly(let forward): pose.dollied(forward: forward)
        case .reset: .identity
        }
    }
}
