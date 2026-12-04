import Foundation

/// Where a headset's wearer looks: a ray from the head, `direction` a unit
/// vector in the room's space.
public struct GazeRay: Equatable, Sendable {
    public let origin: Vector3
    public let direction: Vector3

    public init(origin: Vector3, direction: Vector3) {
        self.origin = origin
        self.direction = direction
    }
}

public extension HeadPose {
    /// The gaze through `point` on the view of `size`, as a pinhole camera
    /// of `focalLength` (in the same units as the point) sees it: right of
    /// centre looks along the head's right, above it along its up.
    func gaze(through point: Point, on size: Size, focalLength: Double) -> GazeRay {
        let across = (point.x - size.width / 2) / focalLength
        let above = (size.height / 2 - point.y) / focalLength
        let ray = right * across + up * above + forward
        let length = (ray.x * ray.x + ray.y * ray.y + ray.z * ray.z).squareRoot()
        return GazeRay(origin: position, direction: ray * (1 / length))
    }
}
