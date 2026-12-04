import Foundation
import Testing
@testable import BaguetteDevice

/// Where a Vision Pro wearer's head is and which way it faces — the pose
/// Device Hub's Free Look, Pan, Orbit and Dolly move. Right-handed, Y up,
/// facing −Z; measured on visionOS 27.2: a positive yaw turns the view left,
/// a positive z steps back.
@Suite("HeadPose")
struct HeadPoseTests {

    // MARK: - the default view

    @Test func `should face straight ahead from the origin in the default view`() {
        let pose = HeadPose.identity
        #expect(pose.position == Vector3(x: 0, y: 0, z: 0))
        #expect(close(pose.rotation, Quaternion(x: 0, y: 0, z: 0, w: 1)))
    }

    // MARK: - rotation

    @Test func `should turn left about the vertical axis when yawed positively`() {
        let pose = HeadPose(position: .zero, yaw: 30, pitch: 0)
        #expect(close(pose.rotation, Quaternion(x: 0, y: sin(15 * .pi / 180), z: 0, w: cos(15 * .pi / 180))))
    }

    @Test func `should tilt about the sideways axis when pitched`() {
        let pose = HeadPose(position: .zero, yaw: 0, pitch: 20)
        #expect(close(pose.rotation, Quaternion(x: sin(10 * .pi / 180), y: 0, z: 0, w: cos(10 * .pi / 180))))
    }

    @Test func `should turn first and then tilt when both yawed and pitched`() {
        let pose = HeadPose(position: .zero, yaw: 90, pitch: 30)
        // Turned to face −X, then tilted up: right ends at −Z.
        #expect(close(pose.forward, Vector3(x: -cos(.pi / 6), y: 0.5, z: 0)))
        #expect(close(pose.right, Vector3(x: 0, y: 0, z: -1)))
        #expect(close(rotate(Vector3(x: 0, y: 0, z: -1), by: pose.rotation), pose.forward))
    }

    @Test func `should never pitch past looking straight up or down`() {
        #expect(HeadPose(position: .zero, yaw: 0, pitch: 120).pitch == HeadPose.pitchLimit)
        #expect(HeadPose(position: .zero, yaw: 0, pitch: -120).pitch == -HeadPose.pitchLimit)
    }

    // MARK: - around the head

    @Test func `should place a point along the head's own right, up and ahead`() {
        let head = HeadPose(position: Vector3(x: 1, y: 1, z: 1), yaw: 90, pitch: 0)
        // Turned left a quarter: its right is −Z, ahead is −X.
        #expect(close(head.point(right: 0.2, up: -0.25, ahead: 0.35), Vector3(x: 0.65, y: 0.75, z: 0.8)))
    }

    // MARK: - Free Look

    @Test func `should turn the view without moving when looked around`() {
        let pose = HeadPose(position: Vector3(x: 1, y: 2, z: 3), yaw: 10, pitch: 5)
            .looked(yaw: 20, pitch: -15)
        #expect(pose == HeadPose(position: Vector3(x: 1, y: 2, z: 3), yaw: 30, pitch: -10))
    }

    // MARK: - Pan

    @Test func `should slide sideways and up without turning when panned`() {
        let pose = HeadPose(position: .zero, yaw: 90, pitch: 0).panned(right: 1, up: 0.5)
        // Turned 90° left, the head's right is −Z.
        #expect(close(pose.position, Vector3(x: 0, y: 0.5, z: -1)))
        #expect(pose.yaw == 90)
    }

    // MARK: - Dolly

    @Test func `should step along the way it faces when dollied`() {
        let pose = HeadPose(position: .zero, yaw: 0, pitch: 0).dollied(forward: 0.5)
        #expect(close(pose.position, Vector3(x: 0, y: 0, z: -0.5)))
    }

    @Test func `should step back when dollied by a negative distance`() {
        let pose = HeadPose.identity.dollied(forward: -0.5)
        #expect(close(pose.position, Vector3(x: 0, y: 0, z: 0.5)))
    }

    // MARK: - Orbit

    @Test func `should circle the point ahead and keep facing it when orbited`() {
        let pose = HeadPose.identity.orbited(yaw: -90, pitch: 0)
        // The pivot is a metre ahead, at (0, 0, −1); a quarter turn right
        // brings the head round to its left side, facing +X towards it.
        #expect(close(pose.position, Vector3(x: -1, y: 0, z: -1)))
        #expect(close(pose.forward, Vector3(x: 1, y: 0, z: 0)))
    }

    @Test func `should rise over the point ahead when orbited downwards`() {
        let pose = HeadPose.identity.orbited(yaw: 0, pitch: -90)
        let pivot = Vector3(x: 0, y: 0, z: -HeadPose.orbitRadius)
        // Pitch stops short of straight down, so the head stays a radius from the pivot.
        let away: Vector3 = pose.position + pivot * -1
        let distance: Double = (away.x * away.x + away.y * away.y + away.z * away.z).squareRoot()
        #expect(close(distance, HeadPose.orbitRadius))
        #expect(pose.position.y > 0.99)
        #expect(pose.pitch == -HeadPose.pitchLimit)
    }
}

private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }
private func close(_ a: Vector3, _ b: Vector3) -> Bool { close(a.x, b.x) && close(a.y, b.y) && close(a.z, b.z) }
private func close(_ a: Quaternion, _ b: Quaternion) -> Bool {
    close(a.x, b.x) && close(a.y, b.y) && close(a.z, b.z) && close(a.w, b.w)
}

/// `v` turned by the unit quaternion `q`: v + 2w(u×v) + 2u×(u×v).
private func rotate(_ v: Vector3, by q: Quaternion) -> Vector3 {
    func cross(_ a: Vector3, _ b: Vector3) -> Vector3 {
        Vector3(x: a.y * b.z - a.z * b.y, y: a.z * b.x - a.x * b.z, z: a.x * b.y - a.y * b.x)
    }
    let u = Vector3(x: q.x, y: q.y, z: q.z)
    let t = cross(u, v) * 2
    return v + t * q.w + cross(u, t)
}
