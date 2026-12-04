import Foundation

/// Where a Vision Pro wearer's head is and which way it faces — what Device
/// Hub's Free Look, Pan, Orbit and Dolly move.
///
/// Right-handed, Y up, facing −Z at rest; position in metres, yaw and pitch
/// in degrees. A positive yaw turns left and a positive pitch looks up; a
/// positive z is behind where the default view stands (measured on visionOS
/// 27.2). There is no roll: none of Device Hub's controls tilts the head
/// sideways, and keeping the pose as yaw then pitch is what stops a pitch
/// from flipping the view over.
public struct HeadPose: Equatable, Sendable {
    /// How far the head pitches, either way: short of straight up or down,
    /// where yaw stops meaning anything.
    public static let pitchLimit: Double = 89
    /// How far ahead of the head an orbit's pivot is, in metres.
    public static let orbitRadius: Double = 1

    /// The default view: at the origin, facing straight ahead.
    public static let identity = HeadPose(position: .zero, yaw: 0, pitch: 0)

    public let position: Vector3
    public let yaw: Double
    public let pitch: Double

    public init(position: Vector3, yaw: Double, pitch: Double) {
        self.position = position
        self.yaw = yaw
        self.pitch = min(max(pitch, -Self.pitchLimit), Self.pitchLimit)
    }

    /// The head's orientation: the yaw about Y, then the pitch about the
    /// turned X.
    public var rotation: Quaternion {
        let a = sin(radians(yaw) / 2), c = cos(radians(yaw) / 2)
        let b = sin(radians(pitch) / 2), d = cos(radians(pitch) / 2)
        return Quaternion(x: c * b, y: d * a, z: -a * b, w: c * d)
    }

    /// The way the head faces.
    var forward: Vector3 {
        let y = radians(yaw), p = radians(pitch)
        return Vector3(x: -sin(y) * cos(p), y: sin(p), z: -cos(y) * cos(p))
    }

    /// The head's right, level with the floor.
    var right: Vector3 {
        let y = radians(yaw)
        return Vector3(x: cos(y), y: 0, z: -sin(y))
    }

    /// The head's up, tilted with its pitch.
    var up: Vector3 {
        let y = radians(yaw), p = radians(pitch)
        return Vector3(x: sin(y) * sin(p), y: cos(p), z: cos(y) * sin(p))
    }

    /// The point `right`, `up` and `ahead` metres from the head along its
    /// own axes — where a hand held before it is.
    public func point(right across: Double, up rise: Double, ahead distance: Double) -> Vector3 {
        position + right * across + up * rise + forward * distance
    }

    /// Free Look: the head turns where it stands.
    public func looked(yaw: Double, pitch: Double) -> HeadPose {
        HeadPose(position: position, yaw: self.yaw + yaw, pitch: self.pitch + pitch)
    }

    /// Pan: the head slides along its own right and up, still facing the
    /// same way.
    public func panned(right distance: Double, up rise: Double) -> HeadPose {
        HeadPose(position: position + right * distance + up * rise, yaw: yaw, pitch: pitch)
    }

    /// Dolly: the head steps along the way it faces; a negative distance
    /// steps back.
    public func dollied(forward distance: Double) -> HeadPose {
        HeadPose(position: position + forward * distance, yaw: yaw, pitch: pitch)
    }

    /// Orbit: the head circles the point `orbitRadius` ahead of it and keeps
    /// facing that point.
    public func orbited(yaw: Double, pitch: Double) -> HeadPose {
        let pivot = position + forward * Self.orbitRadius
        let turned = looked(yaw: yaw, pitch: pitch)
        return HeadPose(position: pivot + turned.forward * -Self.orbitRadius, yaw: turned.yaw, pitch: turned.pitch)
    }
}

/// An orientation as a unit quaternion, `x y z w` — the order the headset's
/// pose message carries it in.
public struct Quaternion: Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let z: Double
    public let w: Double

    public init(x: Double, y: Double, z: Double, w: Double) {
        self.x = x
        self.y = y
        self.z = z
        self.w = w
    }
}

public extension Vector3 {
    static let zero = Vector3(x: 0, y: 0, z: 0)

    static func + (a: Vector3, b: Vector3) -> Vector3 { Vector3(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z) }
    static func * (v: Vector3, k: Double) -> Vector3 { Vector3(x: v.x * k, y: v.y * k, z: v.z * k) }
}

private func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
