import Foundation
import Testing
import Mockable
@testable import Baguette
@testable import BaguetteDevice

@Suite("Input abilities")
struct InputAbilitiesTests {

    @Test func `should drive a device's buttons and keys when it has nothing to touch`() throws {
        let devices = routeDevices(name: "Apple TV") {
            $0.register(.buttons) { ButtonLayout([button("select", .remote)]) }
            $0.register(.key) { MockKey() as any Key }
        }

        let input = try devices.device("U").input()

        #expect(input.names == ["buttons", "key"])
    }

    @Test func `should refuse a device's input, naming touch, when it has nothing to touch, press or key`() throws {
        let devices = routeDevices(name: "Apple TV") { $0.register(.scroll) { MockScroll() as any Scroll } }

        #expect(throws: DeviceError.unable(ability: "touch", device: "Apple TV")) {
            try devices.device("U").input()
        }
    }

    @Test func `should refuse a key for a device without one, naming it`() {
        let touch = MockTouch()
        let dispatcher = GestureDispatcher(input: .input(of: "Test iPhone", touch: touch))

        let ack = dispatcher.dispatch(line: #"{"type":"key","code":"KeyA"}"#)

        #expect(ack == #"{"ok":false,"error":"Test iPhone can't do key"}"#)
    }

    @Test func `should refuse a button for a device without one, naming it`() {
        let dispatcher = GestureDispatcher(input: .input(of: "Test iPhone", touch: MockTouch()))

        let ack = dispatcher.dispatch(line: #"{"type":"button","button":"home"}"#)

        #expect(ack == #"{"ok":false,"error":"Test iPhone can't do buttons"}"#)
    }

    @Test func `should refuse a scroll by name on a screen whose wheel doesn't work`() {
        let screen = InputMocks()
        screen.hasWheel = false

        let ack = GestureDispatcher(input: .input(of: "iPhone 17", all: screen))
            .dispatch(line: #"{"type":"scroll","deltaX":0,"deltaY":-10}"#)

        #expect(ack == #"{"ok":false,"error":"iPhone 17 can't do scroll"}"#)
    }

    @Test func `should list only the input a device has`() {
        let phone = Abilities.input(of: "Test iPhone", touch: MockTouch())
        let sim = Abilities.input(of: "iPhone 17", all: AllInput())

        #expect(phone.names == ["touch"])
        #expect(sim.names == ["touch", "buttons", "key", "scroll", "type"])
    }

    @Test func `should type by keystrokes on a device that has keys`() throws {
        let input = Abilities.input(of: "iPhone 17", touch: MockTouch(), key: MockKey())

        #expect(try input.require(.typing) is KeystrokeTyping)
    }

    @Test func `should make a screen's input once, so a finger stays on the touch it went down on`() throws {
        let made = Counter()
        var table = Abilities(device: "iPhone Duo")
        table.register(.touch) { made.increment(); return MockTouch() as any Touch }

        let screen = table.resolvingInputOnce()
        _ = try screen.require(.touch)
        _ = try screen.require(.touch)

        #expect(made.count == 1)
    }

    @Test func `should land a keystroke on the device's keys`() {
        let input = InputMocks()
        given(input.key).key(.any, modifiers: .any, duration: .any).willReturn(true)

        let landed = Keystroke(key: KeyboardKey.from(wireCode: "KeyA")!, modifiers: [.shift]).execute(on: input.key)

        #expect(landed)
        verify(input.key).key(.any, modifiers: .value([.shift]), duration: .any).called(1)
    }

    @Test func `should land a press on the device's buttons`() {
        let home = button("home", .toolbar)

        #expect(Press(button: "home").execute(on: ButtonLayout([home])))
        verify(home).press(holding: .value(.tap)).called(1)
    }

    @Test func `should register a surface's buttons only when it lays some out`() {
        let none = InputMocks()
        let some = InputMocks()
        some.layout = ButtonLayout([button("power", .body)])

        #expect(Abilities.input(of: "CarPlay", all: none).names == ["touch", "hand", "key", "scroll", "type"])
        #expect(Abilities.input(of: "iPhone 17", all: some).names == ["touch", "hand", "buttons", "key", "scroll", "type"])
    }

    // MARK: - a hand: several fingers at once

    @Test func `should refuse several fingers by name on a screen with no hand`() {
        let dispatcher = GestureDispatcher(input: .input(of: "CarPlay", touch: MockTouch()))

        let ack = dispatcher.dispatch(line: #"{"type":"fingers","from":[{"x":1,"y":2},{"x":3,"y":2},{"x":5,"y":2}],"to":[{"x":1,"y":9},{"x":3,"y":9},{"x":5,"y":9}],"width":10,"height":20}"#)

        #expect(ack == #"{"ok":false,"error":"CarPlay can't do hand"}"#)
    }

    @Test func `should put several fingers down on a screen whose touch is also a hand`() {
        let input = InputMocks()
        given(input.hand).fingers(from: .any, to: .any, size: .any, duration: .any).willReturn(true)
        let dispatcher = GestureDispatcher(input: input.abilities)

        let ack = dispatcher.dispatch(line: #"{"type":"fingers","from":[{"x":1,"y":2},{"x":3,"y":2},{"x":5,"y":2}],"to":[{"x":1,"y":9},{"x":3,"y":9},{"x":5,"y":9}],"width":10,"height":20}"#)

        #expect(ack == #"{"ok":true}"#)
        verify(input.hand).fingers(from: .any, to: .any, size: .any, duration: .any).called(1)
    }

    @Test func `should keep a screen's hand on its touch, so fingers lift where they went down`() throws {
        let made = Counter()
        var table = Abilities(device: "iPhone 17")
        table.register(.touch) { made.increment(); return InputMocks() as any Touch }
        table.register(.hand, playedBy: .touch)

        let screen = table.resolvingInputOnce()
        let touch = try screen.require(.touch)
        let hand = try screen.require(.hand)

        #expect(made.count == 1)
        #expect(touch as AnyObject === hand as AnyObject)
    }

    @Test func `should give a screen no hand when its touch is not one`() throws {
        let devices = routeDevices(name: "Mac") { $0.register(.touch) { MockTouch() as any Touch } }

        #expect(try devices.device("U").input().names == ["touch"])
    }

    @Test func `should land a wheel event on the device's scroll`() {
        let input = InputMocks()
        given(input.scroll).scroll(deltaX: .any, deltaY: .any).willReturn(true)

        #expect(WheelEvent(deltaX: 0, deltaY: -40).execute(on: input.scroll))
        verify(input.scroll).scroll(deltaX: .value(0), deltaY: .value(-40)).called(1)
    }
}

private final class Counter: @unchecked Sendable {
    private(set) var count = 0
    func increment() { count += 1 }
}

/// A surface that plays every input role, as a simulator's HID does.
private struct AllInput: HID {
    func tap(at point: Point, size: Size, duration: Double, edge: DeviceEdge?) -> Bool { true }
    func swipe(from start: Point, to end: Point, size: Size, duration: Double) -> Bool { true }
    func touch1(phase: GesturePhase, at point: Point, size: Size, edge: DeviceEdge?) -> Bool { true }
    func touch2(phase: GesturePhase, first: Point, second: Point, size: Size) -> Bool { true }
    func twoFingerPath(start1: Point, end1: Point, start2: Point, end2: Point, size: Size, duration: Double) -> Bool { true }
    var buttons: ButtonLayout { ButtonLayout([button("power", .body)]) }
    func key(_ key: KeyboardKey, modifiers: Set<KeyModifier>, duration: Double) -> Bool { true }
    func scroll(deltaX: Double, deltaY: Double) -> Bool { true }
}
