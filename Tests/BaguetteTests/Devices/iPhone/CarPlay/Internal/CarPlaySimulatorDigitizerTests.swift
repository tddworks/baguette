import CoreGraphics
import Foundation
import Mockable
import Testing
@testable import BaguetteDeviceFamilies

/// A finger on a phone's CarPlay becomes the Mac's mouse on the car's
/// screen inside CarPlay Simulator's window: down where it lands, dragged as
/// it moves, up where it lifts — mapped against the window where it is now.
@Suite("CarPlaySimulatorDigitizer")
struct CarPlaySimulatorDigitizerTests {

    private let car = CarPlaySimulatorCar(number: 6758, frame: CGRect(x: 2543, y: 845, width: 760, height: 708))

    private func recording(_ events: Events, answer: Bool = true) -> MockMouse {
        let mouse = MockMouse()
        given(mouse).perform(.any).willProduce { events.add($0); return answer }
        return mouse
    }

    @Test func `should press the mouse where a finger lands on the car's screen`() {
        let events = Events()
        let digitizer = CarPlaySimulatorDigitizer(car: { car }, mouse: recording(events))

        #expect(digitizer.report([Contact(x: 0.5, y: 0.5)], touching: true, edge: nil))

        #expect(events.all == [MouseEvent(.down, at: CGPoint(x: 2923, y: 1128.5))])
    }

    @Test func `should drag while the finger moves and lift where it lifts`() {
        let events = Events()
        let digitizer = CarPlaySimulatorDigitizer(car: { car }, mouse: recording(events))

        _ = digitizer.report([Contact(x: 0, y: 0)], touching: true, edge: nil)
        _ = digitizer.report([Contact(x: 1, y: 0)], touching: true, edge: nil)
        _ = digitizer.report([Contact(x: 1, y: 1)], touching: false, edge: nil)

        #expect(events.all == [
            MouseEvent(.down, at: CGPoint(x: 2553, y: 907)),
            MouseEvent(.drag, at: CGPoint(x: 3293, y: 907)),
            MouseEvent(.up, at: CGPoint(x: 3293, y: 1350)),
        ])
    }

    @Test func `should press again for the next finger after one lifts`() {
        let events = Events()
        let digitizer = CarPlaySimulatorDigitizer(car: { car }, mouse: recording(events))

        _ = digitizer.report([Contact(x: 0, y: 0)], touching: true, edge: nil)
        _ = digitizer.report([Contact(x: 0, y: 0)], touching: false, edge: nil)
        _ = digitizer.report([Contact(x: 0, y: 0)], touching: true, edge: nil)

        #expect(events.all.map(\.kind) == [.down, .up, .down])
    }

    @Test func `should land on the car's screen where the window is now when it has moved`() {
        let events = Events()
        let moved = CarPlaySimulatorCar(number: 6758, frame: CGRect(x: 100, y: 50, width: 760, height: 708))
        let digitizer = CarPlaySimulatorDigitizer(car: { moved }, mouse: recording(events))

        _ = digitizer.report([Contact(x: 0, y: 0)], touching: true, edge: nil)

        #expect(events.all == [MouseEvent(.down, at: CGPoint(x: 110, y: 112))])
    }

    /// A mouse is one pointer: a second finger can't be played.
    @Test func `should refuse two fingers on the car`() {
        let events = Events()
        let digitizer = CarPlaySimulatorDigitizer(car: { car }, mouse: recording(events))

        #expect(!digitizer.report([Contact(x: 0.2, y: 0.5), Contact(x: 0.8, y: 0.5)], touching: true, edge: nil))
        #expect(events.all.isEmpty)
    }

    @Test func `should refuse a finger when CarPlay Simulator shows no car for the phone`() {
        let events = Events()
        let digitizer = CarPlaySimulatorDigitizer(car: { nil }, mouse: recording(events))

        #expect(!digitizer.report([Contact(x: 0.5, y: 0.5)], touching: true, edge: nil))
        #expect(events.all.isEmpty)
    }

    @Test func `should report a finger lost when the mouse can't be moved`() {
        let digitizer = CarPlaySimulatorDigitizer(car: { car }, mouse: recording(Events(), answer: false))

        #expect(!digitizer.report([Contact(x: 0.5, y: 0.5)], touching: true, edge: nil))
    }
}

private final class Events: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [MouseEvent] = []
    func add(_ batch: [MouseEvent]) { lock.withLock { events += batch } }
    var all: [MouseEvent] { lock.withLock { events } }
}
