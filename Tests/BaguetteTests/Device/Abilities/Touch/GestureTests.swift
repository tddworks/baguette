import Testing
import Mockable
@testable import Baguette
@testable import BaguetteDevice

// MARK: - Tap

@Suite("Tap")
struct TapTests {
    @Test func `should read a tap's point, size and duration`() throws {
        let gesture = try Tap.parse([
            "x": 10.0, "y": 20.0, "width": 100.0, "height": 200.0, "duration": 0.1
        ])
        #expect(gesture == Tap(at: Point(x: 10, y: 20),
                                size: Size(width: 100, height: 200),
                                duration: 0.1))
    }

    @Test func `should hold a tap for 50ms when no duration is given`() throws {
        let gesture = try Tap.parse(["x": 0, "y": 0, "width": 1, "height": 1])
        #expect(gesture.duration == 0.05)
    }

    @Test func `should tap the simulator at the given point, size and duration`() {
        let input = InputMocks()
        given(input.touch).tap(at: .any, size: .any, duration: .any, edge: .any).willReturn(true)
        let tap = Tap(at: Point(x: 5, y: 6), size: Size(width: 100, height: 200), duration: 0.07)

        #expect(tap.execute(on: input))
        verify(input.touch).tap(
            at: .value(Point(x: 5, y: 6)),
            size: .value(Size(width: 100, height: 200)),
            duration: .value(0.07),
            edge: .value(nil)
        ).called(1)
    }

    // A one-shot tap can name the screen edge it starts on, exactly
    // like the streaming touch path already does. Without it the CLI
    // could not express what the browser's touch source sends for the
    // same point — see issue #75.
    @Test func `should read the screen edge a tap starts on`() throws {
        let gesture = try Tap.parse([
            "x": 742, "y": 44, "width": 800, "height": 480, "edge": "top"
        ])
        #expect(gesture == Tap(at: Point(x: 742, y: 44),
                               size: Size(width: 800, height: 480),
                               duration: 0.05,
                               edge: .top))
    }

    @Test func `should leave a tap's edge unset when none is given`() throws {
        #expect(try Tap.parse(["x": 0, "y": 0, "width": 1, "height": 1]).edge == nil)
    }

    // A typo must not silently become an interior tap — that is the
    // exact swallowed-tap failure the edge hint exists to cure.
    @Test func `should reject a tap when its edge is unrecognised`() {
        #expect(throws: GestureError.invalidValue("edge", expected: "left | top | right | bottom")) {
            try Tap.parse(["x": 0, "y": 0, "width": 1, "height": 1, "edge": "Top"])
        }
    }

    @Test func `should tap the simulator from the named screen edge when an edge is given`() {
        let input = InputMocks()
        given(input.touch).tap(at: .any, size: .any, duration: .any, edge: .any).willReturn(true)
        let tap = Tap(at: Point(x: 742, y: 44),
                      size: Size(width: 800, height: 480),
                      duration: 0.05,
                      edge: .top)

        #expect(tap.execute(on: input))
        verify(input.touch).tap(
            at: .value(Point(x: 742, y: 44)),
            size: .value(Size(width: 800, height: 480)),
            duration: .value(0.05),
            edge: .value(.top)
        ).called(1)
    }
}

// MARK: - Swipe

@Suite("Swipe")
struct SwipeTests {
    @Test func `should read a swipe's start, end, size and duration`() throws {
        let g = try Swipe.parse([
            "startX": 1, "startY": 2, "endX": 3, "endY": 4,
            "width": 100, "height": 200, "duration": 0.3
        ])
        #expect(g == Swipe(from: Point(x: 1, y: 2),
                           to:   Point(x: 3, y: 4),
                           size: Size(width: 100, height: 200),
                           duration: 0.3))
    }

    @Test func `should take 250ms over a swipe when no duration is given`() throws {
        let g = try Swipe.parse([
            "startX": 0, "startY": 0, "endX": 1, "endY": 1, "width": 1, "height": 1
        ])
        #expect(g.duration == 0.25)
    }

    @Test func `should swipe the simulator between the given points`() {
        let input = InputMocks()
        given(input.touch).swipe(from: .any, to: .any, size: .any, duration: .any).willReturn(true)
        let g = Swipe(from: .init(x: 0, y: 0), to: .init(x: 10, y: 10),
                      size: Size(width: 100, height: 200), duration: 0.2)

        _ = g.execute(on: input)
        verify(input.touch).swipe(
            from: .value(Point(x: 0, y: 0)),
            to:   .value(Point(x: 10, y: 10)),
            size: .value(Size(width: 100, height: 200)),
            duration: .value(0.2)
        ).called(1)
    }
}

// MARK: - Touch1

@Suite("Touch1")
struct Touch1Tests {
    @Test func `should read a one-finger touch's phase, point and size`() throws {
        let g = try Touch1.parse([
            "phase": "move", "x": 1, "y": 2, "width": 3, "height": 4
        ])
        #expect(g == Touch1(phase: .move, at: Point(x: 1, y: 2), size: Size(width: 3, height: 4)))
    }

    @Test func `should reject a one-finger touch when its phase is unknown`() {
        #expect(throws: GestureError.invalidValue("phase", expected: "down | move | up")) {
            try Touch1.parse(["phase": "wat", "x": 0, "y": 0, "width": 1, "height": 1])
        }
    }

    @Test func `should touch the simulator with one finger at the given phase and point`() {
        let input = InputMocks()
        given(input.touch).touch1(phase: .any, at: .any, size: .any, edge: .any).willReturn(true)
        let g = Touch1(phase: .up, at: Point(x: 5, y: 6), size: Size(width: 100, height: 200))

        _ = g.execute(on: input)
        verify(input.touch).touch1(
            phase: .value(.up),
            at:    .value(Point(x: 5, y: 6)),
            size:  .value(Size(width: 100, height: 200)),
            edge:  .value(nil)
        ).called(1)
    }

    @Test func `should read the screen edge a one-finger touch starts on`() throws {
        let g = try Touch1.parse([
            "phase": "down", "x": 0.5, "y": 0.99,
            "width": 100, "height": 200, "edge": "bottom"
        ])
        #expect(g == Touch1(phase: .down,
                            at: Point(x: 0.5, y: 0.99),
                            size: Size(width: 100, height: 200),
                            edge: .bottom))
    }

    @Test func `should reject a one-finger touch when its edge is unrecognised`() {
        #expect(throws: GestureError.invalidValue("edge", expected: "left | top | right | bottom")) {
            try Touch1.parse(["phase": "down", "x": 0, "y": 0, "width": 1, "height": 1, "edge": "Bottom"])
        }
    }

    @Test func `should touch the simulator with one finger from the named screen edge when an edge is given`() {
        let input = InputMocks()
        given(input.touch).touch1(phase: .any, at: .any, size: .any, edge: .any).willReturn(true)
        let g = Touch1(phase: .down,
                       at: Point(x: 0.5, y: 0.99),
                       size: Size(width: 100, height: 200),
                       edge: .bottom)

        _ = g.execute(on: input)
        verify(input.touch).touch1(
            phase: .value(.down),
            at:    .value(Point(x: 0.5, y: 0.99)),
            size:  .value(Size(width: 100, height: 200)),
            edge:  .value(.bottom)
        ).called(1)
    }
}

// MARK: - Touch2

@Suite("Touch2")
struct Touch2Tests {
    @Test func `should read a two-finger touch's phase, both points and size`() throws {
        let g = try Touch2.parse([
            "phase": "down",
            "x1": 1, "y1": 2, "x2": 3, "y2": 4,
            "width": 100, "height": 200,
        ])
        #expect(g == Touch2(
            phase: .down,
            first:  Point(x: 1, y: 2),
            second: Point(x: 3, y: 4),
            size: Size(width: 100, height: 200)
        ))
    }

    @Test func `should touch the simulator with two fingers at the given phase and points`() {
        let input = InputMocks()
        given(input.touch).touch2(phase: .any, first: .any, second: .any, size: .any).willReturn(true)
        let g = Touch2(phase: .move,
                       first:  Point(x: 1, y: 1),
                       second: Point(x: 2, y: 2),
                       size: Size(width: 100, height: 200))

        _ = g.execute(on: input)
        verify(input.touch).touch2(
            phase:  .value(.move),
            first:  .value(Point(x: 1, y: 1)),
            second: .value(Point(x: 2, y: 2)),
            size:   .value(Size(width: 100, height: 200))
        ).called(1)
    }
}

// MARK: - Scroll

@Suite("Scroll")
struct ScrollTests {
    @Test func `should read a scroll's horizontal and vertical deltas`() throws {
        let g = try WheelEvent.parse(["deltaX": 1, "deltaY": -2])
        #expect(g == WheelEvent(deltaX: 1, deltaY: -2))
    }

    @Test func `should scroll by nothing when no deltas are given`() throws {
        let g = try WheelEvent.parse([:])
        #expect(g == WheelEvent(deltaX: 0, deltaY: 0))
    }

    @Test func `should scroll the simulator by the given deltas`() {
        let input = InputMocks()
        given(input.scroll).scroll(deltaX: .any, deltaY: .any).willReturn(true)

        _ = WheelEvent(deltaX: 5, deltaY: -10).execute(on: input)
        verify(input.scroll).scroll(deltaX: .value(5), deltaY: .value(-10)).called(1)
    }
}

// MARK: - Pinch

@Suite("Pinch")
struct PinchTests {
    @Test func `should read a pinch's centre, spreads and size with a default duration`() throws {
        let g = try Pinch.parse([
            "cx": 100, "cy": 200,
            "startSpread": 60, "endSpread": 240,
            "width": 393, "height": 852
        ])
        #expect(g == Pinch(center: Point(x: 100, y: 200),
                           startSpread: 60, endSpread: 240,
                           size: Size(width: 393, height: 852),
                           duration: 0.6))
    }

    @Test func `should pinch as two fingers moving horizontally about the centre`() {
        let input = InputMocks()
        given(input.touch).twoFingerPath(
            start1: .any, end1: .any, start2: .any, end2: .any,
            size: .any, duration: .any
        ).willReturn(true)

        let g = Pinch(center: Point(x: 100, y: 200),
                      startSpread: 60, endSpread: 240,
                      size: Size(width: 393, height: 852),
                      duration: 0.6)
        _ = g.execute(on: input)

        // start1 = 100 - 30 = 70; end1 = 100 - 120 = -20
        // start2 = 100 + 30 = 130; end2 = 100 + 120 = 220
        verify(input.touch).twoFingerPath(
            start1: .value(Point(x: 70,  y: 200)),
            end1:   .value(Point(x: -20, y: 200)),
            start2: .value(Point(x: 130, y: 200)),
            end2:   .value(Point(x: 220, y: 200)),
            size: .value(Size(width: 393, height: 852)),
            duration: .value(0.6)
        ).called(1)
    }
}

// MARK: - Field

@Suite("Field")
struct FieldTests {
    @Test func `should reject a required number field when its value is not numeric`() {
        #expect(throws: GestureError.invalidValue("x", expected: "number")) {
            _ = try Field.requiredDouble(["x": "abc"], "x")
        }
    }

    @Test func `should reject a required text field when its value is not a string`() {
        #expect(throws: GestureError.invalidValue("name", expected: "string")) {
            _ = try Field.requiredString(["name": 42], "name")
        }
    }

    // `message` derives a CLI-friendly description for every case;
    // exhaustively assert all three so a future case-add fails the suite.
    @Test func `should describe every gesture error in a readable message`() {
        #expect(GestureError.missingField("x").message == "missing field: x")
        #expect(GestureError.invalidValue("x", expected: "number").message
                == "invalid x: expected number")
        #expect(GestureError.unknownKind("frob").message == "unknown kind: frob")
    }
}

// MARK: - Pan

@Suite("Pan")
struct PanTests {
    @Test func `should read a pan's two starting points, delta and size`() throws {
        let g = try Pan.parse([
            "x1": 150, "y1": 500, "x2": 250, "y2": 500,
            "dx": 0, "dy": 200, "width": 393, "height": 852
        ])
        #expect(g == Pan(
            first:  Point(x: 150, y: 500),
            second: Point(x: 250, y: 500),
            dx: 0, dy: 200,
            size: Size(width: 393, height: 852),
            duration: 0.5
        ))
    }

    @Test func `should pan as two fingers moving in parallel by the given delta`() {
        let input = InputMocks()
        given(input.touch).twoFingerPath(
            start1: .any, end1: .any, start2: .any, end2: .any,
            size: .any, duration: .any
        ).willReturn(true)

        let g = Pan(
            first:  Point(x: 150, y: 500),
            second: Point(x: 250, y: 500),
            dx: 0, dy: 200,
            size: Size(width: 393, height: 852),
            duration: 0.5
        )
        _ = g.execute(on: input)

        verify(input.touch).twoFingerPath(
            start1: .value(Point(x: 150, y: 500)),
            end1:   .value(Point(x: 150, y: 700)),
            start2: .value(Point(x: 250, y: 500)),
            end2:   .value(Point(x: 250, y: 700)),
            size: .value(Size(width: 393, height: 852)),
            duration: .value(0.5)
        ).called(1)
    }
}

// MARK: - Fingers

@Suite("Fingers")
struct FingersTests {
    private let from = [Point(x: 100, y: 500), Point(x: 200, y: 500), Point(x: 300, y: 500)]
    private let to = [Point(x: 100, y: 300), Point(x: 200, y: 300), Point(x: 300, y: 300)]
    private let size = Size(width: 393, height: 852)

    private func wire(_ points: [Point]) -> [[String: Double]] { points.map { ["x": $0.x, "y": $0.y] } }

    @Test func `should read where each finger starts and ends, with the size and duration`() throws {
        let g = try Fingers.parse(["from": wire(from), "to": wire(to), "width": 393, "height": 852, "duration": 0.4])
        #expect(g == Fingers(from: from, to: to, size: size, duration: 0.4))
    }

    @Test func `should take half a second when no duration is given`() throws {
        let g = try Fingers.parse(["from": wire(from), "to": wire(to), "width": 393, "height": 852])
        #expect(g.duration == 0.5)
    }

    @Test func `should refuse fingers when their starts and ends don't pair up`() {
        #expect(throws: GestureError.self) {
            try Fingers.parse(["from": wire(from), "to": wire(Array(to.prefix(2))), "width": 393, "height": 852])
        }
    }

    @Test func `should refuse fingers when there are more than a hand has`() {
        let six = (0..<6).map { Point(x: Double($0) * 50, y: 400) }
        #expect(throws: GestureError.self) {
            try Fingers.parse(["from": wire(six), "to": wire(six), "width": 393, "height": 852])
        }
    }

    @Test func `should refuse fingers when where they land is not a list of points`() {
        #expect(throws: GestureError.invalidValue("from", expected: "a list of {x, y}")) {
            try Fingers.parse(["from": "170,650", "to": wire(to), "width": 393, "height": 852])
        }
    }

    @Test func `should refuse fingers when they are given nowhere to land`() {
        #expect(throws: GestureError.missingField("from")) {
            try Fingers.parse(["to": wire(to), "width": 393, "height": 852])
        }
    }

    @Test func `should refuse fingers when a point is not a point`() {
        #expect(throws: GestureError.self) {
            try Fingers.parse(["from": [["x": 1]], "to": [["x": 1, "y": 2]], "width": 393, "height": 852])
        }
    }

    @Test func `should move every finger from where it starts to where it ends`() {
        let hand = MockHand()
        given(hand).fingers(from: .any, to: .any, size: .any, duration: .any).willReturn(true)

        #expect(Fingers(from: from, to: to, size: size, duration: 0.4).execute(on: hand))

        verify(hand).fingers(from: .value(from), to: .value(to), size: .value(size), duration: .value(0.4)).called(1)
    }
}
