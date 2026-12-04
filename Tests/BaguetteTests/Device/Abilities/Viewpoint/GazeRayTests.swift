import Foundation
import Testing
@testable import BaguetteDevice

/// Where the wearer looks when they look at a point on the headset's view:
/// a ray from the head through that point, as a pinhole camera of a given
/// focal length sees it. Measured on visionOS 27.2: f ≈ 0.505 × the width.
@Suite("GazeRay")
struct GazeRayTests {
    private let screen = Size(width: 1920, height: 1080)
    private let f = 0.5 * 1920.0  // a round focal length for the arithmetic

    @Test func `should look straight ahead from the head through the centre of the view`() {
        let ray = HeadPose.identity.gaze(through: Point(x: 960, y: 540), on: screen, focalLength: f)
        #expect(close(ray.origin, .zero))
        #expect(close(ray.direction, Vector3(x: 0, y: 0, z: -1)))
    }

    @Test func `should look right and up through a point right of and above the centre`() {
        let ray = HeadPose.identity.gaze(through: Point(x: 960 + f, y: 540 - f), on: screen, focalLength: f)
        let d = 1 / 3.0.squareRoot()
        #expect(close(ray.direction, Vector3(x: d, y: d, z: -d)))
    }

    @Test func `should look from where the head is`() {
        let head = HeadPose(position: Vector3(x: 1, y: 2, z: 3), yaw: 0, pitch: 0)
        #expect(close(head.gaze(through: Point(x: 960, y: 540), on: screen, focalLength: f).origin, Vector3(x: 1, y: 2, z: 3)))
    }

    @Test func `should turn the gaze with the head`() {
        let turned = HeadPose(position: .zero, yaw: 90, pitch: 0)
        // Turned left a quarter, straight ahead is −X, and the view's right is −Z.
        #expect(close(turned.gaze(through: Point(x: 960, y: 540), on: screen, focalLength: f).direction,
                      Vector3(x: -1, y: 0, z: 0)))
        let d = 1 / 2.0.squareRoot()
        #expect(close(turned.gaze(through: Point(x: 960 + f, y: 540), on: screen, focalLength: f).direction,
                      Vector3(x: -d, y: 0, z: -d)))
    }
}

private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }
private func close(_ a: Vector3, _ b: Vector3) -> Bool { close(a.x, b.x) && close(a.y, b.y) && close(a.z, b.z) }
