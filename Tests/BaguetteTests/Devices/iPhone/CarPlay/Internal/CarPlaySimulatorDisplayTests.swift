import CoreGraphics
import Foundation
import Mockable
import Testing
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// The car's window as a display plane — its screen and its controls: bound
/// to the phone's car, failing closed without one, touched with one finger
/// through the mouse.
@Suite("CarPlaySimulatorDisplay")
struct CarPlaySimulatorDisplayTests {

    @Test func `should explain the screen recording requirement when the car's window cannot be captured`() {
        let simulator = MockCarPlaySimulator()
        given(simulator).canCapture.willReturn(false)
        let display = CarPlaySimulatorDisplay(phone: "Test iPhone", simulator: simulator,
                                              mouse: MockMouse(), screen: { _ in MockScreen() })
        #expect(throws: CarPlaySimulatorError.screenRecordingRequired) { try display.resolve() }
    }

    private let carWindow = HostWindow(
        number: 6758, owner: "CarPlay Simulator", title: "CarPlay Simulator - Test iPhone",
        frame: CGRect(x: 2543, y: 845, width: 760, height: 708))

    private func display(windows: [HostWindow], mouse: any Mouse = MockMouse()) -> CarPlaySimulatorDisplay {
        let simulator = MockCarPlaySimulator()
        given(simulator).canCapture.willReturn(true)
        given(simulator).windows().willReturn(windows)
        return CarPlaySimulatorDisplay(
            phone: "Test iPhone", simulator: simulator, mouse: mouse, screen: { _ in MockScreen() })
    }

    @Test func `should bind the car's whole window in points while the phone's car is showing`() throws {
        let binding = try display(windows: [carWindow]).resolve()

        #expect(binding == DisplayBinding(
            kind: .carPlay, connectedScreenId: 6758, portName: "CarPlay Simulator",
            size: Size(width: 760, height: 708)))
    }

    /// Never a phone-sized stand-in: no car, no CarPlay plane.
    @Test func `should fail closed when CarPlay Simulator shows no car for the phone`() {
        #expect(throws: FramebufferSelectionError.noMatchingFramebuffer(.carPlay)) {
            try display(windows: []).resolve()
        }
    }

    @Test func `should tap the car with the mouse, pressed and lifted where the finger was`() {
        let mouse = MockMouse()
        let events = Recorded()
        given(mouse).perform(.any).willProduce { events.add($0); return true }

        let tapped = display(windows: [carWindow], mouse: mouse).input()
            .tap(at: Point(x: 380, y: 354), size: Size(width: 760, height: 708), duration: 0, edge: nil)

        #expect(tapped)
        #expect(events.all == [
            MouseEvent(.down, at: CGPoint(x: 2923, y: 1199)), MouseEvent(.up, at: CGPoint(x: 2923, y: 1199)),
        ])
    }

    /// The car's controls are tapped in its window like anything else;
    /// buttons, keys and scrolls are refused rather than dropped.
    @Test func `should refuse buttons, keys and scrolls on the car`() {
        let input = display(windows: [carWindow]).input()

        #expect(!input.button(.navigation(.home), duration: 0))
        #expect(input.available.isEmpty)
        #expect(!input.key(KeyboardKey.from(wireCode: "KeyA")!, modifiers: [], duration: 0))
        #expect(!input.scroll(deltaX: 0, deltaY: 10))
    }
}

private final class Recorded: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [MouseEvent] = []
    func add(_ batch: [MouseEvent]) { lock.withLock { events += batch } }
    var all: [MouseEvent] { lock.withLock { events } }
}
