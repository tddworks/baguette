import Testing
@testable import BaguetteDevice

/// One of Device Hub's camera controls, in degrees and metres — what it
/// does to the head's pose.
@Suite("ViewpointMove")
struct ViewpointMoveTests {
    private let start = HeadPose(position: Vector3(x: 0.5, y: 0, z: 0), yaw: 10, pitch: 0)

    @Test func `should turn the head in place when looking`() {
        #expect(ViewpointMove.look(yaw: 20, pitch: 5).applied(to: start) == start.looked(yaw: 20, pitch: 5))
    }

    @Test func `should slide the head when panning`() {
        #expect(ViewpointMove.pan(right: 1, up: -1).applied(to: start) == start.panned(right: 1, up: -1))
    }

    @Test func `should circle the point ahead when orbiting`() {
        #expect(ViewpointMove.orbit(yaw: 45, pitch: 10).applied(to: start) == start.orbited(yaw: 45, pitch: 10))
    }

    @Test func `should step along the gaze when dollying`() {
        #expect(ViewpointMove.dolly(forward: 2).applied(to: start) == start.dollied(forward: 2))
    }

    @Test func `should return to the default view when reset`() {
        #expect(ViewpointMove.reset.applied(to: start) == .identity)
    }
}
