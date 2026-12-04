import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDevice

/// A drag across a headset's screen in one of Device Hub's camera modes, as
/// the page sends it: points moved, on a screen of a size. Every mode grabs
/// the world — what is under the pointer follows it.
@Suite("ViewpointDrag")
struct ViewpointDragTests {
    private func drag(_ move: String, dx: Double, dy: Double) throws -> ViewpointMove {
        try ViewpointDrag.parse([
            "type": "viewpoint", "move": move, "dx": dx, "dy": dy, "width": 200, "height": 100,
        ]).move
    }

    @Test func `should turn the head left and up when the world is looked across to the right and down`() throws {
        #expect(try drag("look", dx: 100, dy: 50) == .look(yaw: 45, pitch: 45))
    }

    @Test func `should slide the head left and up when the world is panned right and down`() throws {
        #expect(try drag("pan", dx: 100, dy: 50) == .pan(right: -0.5, up: 0.5))
    }

    @Test func `should circle the head left and over when the world is orbited right and down`() throws {
        #expect(try drag("orbit", dx: 100, dy: 50) == .orbit(yaw: -90, pitch: -45))
    }

    @Test func `should step forward when dollied by a drag upwards`() throws {
        #expect(try drag("dolly", dx: 30, dy: -50) == .dolly(forward: 1))
    }

    @Test func `should return to the default view when reset with no drag at all`() throws {
        #expect(try ViewpointDrag.parse(["move": "reset"]).move == .reset)
    }

    @Test func `should refuse a camera mode Device Hub has no control for`() {
        #expect(throws: GestureError.invalidValue("move", expected: "look | pan | orbit | dolly | reset")) {
            try drag("roll", dx: 1, dy: 1)
        }
    }

    @Test func `should refuse a drag when the screen size is missing`() {
        #expect(throws: GestureError.missingField("width")) {
            try ViewpointDrag.parse(["move": "look", "dx": 1, "dy": 1])
        }
    }

    @Test func `should refuse a drag on a screen with no area`() {
        #expect(throws: GestureError.invalidValue("width", expected: "a positive number")) {
            try ViewpointDrag.parse(["move": "look", "dx": 1, "dy": 1, "width": 0, "height": 100])
        }
    }

    @Test func `should move the headset's viewpoint by the dragged move`() {
        let viewpoint = MockViewpoint()
        given(viewpoint).move(.any).willReturn(true)

        #expect(ViewpointDrag(move: .dolly(forward: 1)).execute(on: viewpoint))
        verify(viewpoint).move(.value(.dolly(forward: 1))).called(1)
    }

    @Test func `should be read from the wire by its type`() throws {
        #expect(try GestureRegistry.standard.parse(["type": "viewpoint", "move": "reset"]) is ViewpointDrag)
    }
}
