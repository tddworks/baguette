import Testing
import Foundation
import Mockable
@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// On iPhone Duo the legacy button path lands on a touchscreen service
/// and SpringBoard ignores it; the keys Device Hub presses ride the guest
/// daemon's own buttons service. A foldable's input presses those keys
/// the way Device Hub does and leaves everything else to the panel.
@Suite("FoldableInput")
struct FoldableInputTests {

    final class Presses: @unchecked Sendable {
        var keys: [(HIDUsage, [HIDUsage], TimeInterval)] = []
    }

    private func make(refusing: Bool = false) -> (FoldableInput, InputMocks, Presses) {
        let touches = InputMocks()
        let keys = MockDeviceKeys()
        let presses = Presses()
        given(keys).press(.any, holding: .any, hold: .any).willProduce { usage, modifiers, hold in
            if refusing { throw HingeError.toolMissing }
            presses.keys.append((usage, modifiers, hold))
        }
        return (FoldableInput(touches: touches, keys: keys), touches, presses)
    }

    private func press(_ input: FoldableInput, _ name: String, seconds: Double = 0) -> Bool {
        input.buttons.button(named: name)?.press(holding: Hold(seconds: seconds)) ?? false
    }

    @Test func `should press a foldable's body buttons and lock as Device Hub presses them`() {
        let (input, _, presses) = make()
        #expect(press(input, "volume-up"))
        #expect(press(input, "volume-down"))
        #expect(press(input, "power"))
        #expect(press(input, "lock"))
        #expect(press(input, "action", seconds: 2))
        #expect(presses.keys.map(\.0) == [
            HIDUsage(page: 12, usage: 233), HIDUsage(page: 12, usage: 234),
            HIDUsage(page: 12, usage: 48), HIDUsage(page: 12, usage: 48),
            HIDUsage(page: 0xFF00, usage: 0x66),
        ])
        // Device Hub holds a key a quarter second; a longer hold is the caller's.
        #expect(presses.keys.map(\.2) == [0.25, 0.25, 0.25, 0.25, 2])
    }

    @Test(arguments: [true, false])
    func `should have a wheel on a foldable only when its panel has one`(works: Bool) {
        let (input, touches, _) = make()
        touches.hasWheel = works

        #expect(input.hasWheel == works)
    }

    @Test func `should lay out a foldable's body as Device Hub's buttons and keep the panel's toolbar`() {
        let (input, touches, _) = make()
        touches.layout = ButtonLayout([
            button("power", .body), button("home", .toolbar), button("lock", .toolbar), button("app-switcher", .toolbar),
        ])

        #expect(input.buttons.buttons.map(\.name)
            == ["power", "volume-up", "volume-down", "action", "lock", "home", "app-switcher"])
        #expect(input.buttons.buttons.map(\.placement)
            == [.body, .body, .body, .body, .toolbar, .toolbar, .toolbar])
    }

    @Test func `should send touches and the toolbar's buttons to the panel on a foldable`() {
        let (input, touches, presses) = make()
        let home = button("home", .toolbar)
        touches.layout = ButtonLayout([home])
        given(touches.touch).tap(at: .any, size: .any, duration: .any, edge: .any).willReturn(true)
        #expect(input.tap(at: Point(x: 1, y: 2), size: Size(width: 10, height: 20), duration: 0.05, edge: nil))
        #expect(press(input, "home"))
        #expect(presses.keys.isEmpty)
        verify(home).press(holding: .value(.tap)).called(1)
    }

    @Test func `should send several fingers to the panel on a foldable`() {
        let (input, touches, _) = make()
        let three = [Point(x: 1, y: 2), Point(x: 3, y: 2), Point(x: 5, y: 2)]
        given(touches.hand).fingers(from: .any, to: .any, size: .any, duration: .any).willReturn(true)

        #expect(input.fingers(from: three, to: three, size: Size(width: 10, height: 20), duration: 0.3))

        verify(touches.hand).fingers(from: .value(three), to: .value(three), size: .any, duration: .value(0.3)).called(1)
    }

    @Test func `should fail a press when the guest refuses the key`() {
        let (input, _, _) = make(refusing: true)
        #expect(!press(input, "volume-up"))
    }

    @Test func `should type a key on a foldable through the guest with its modifiers held`() {
        let (input, touches, presses) = make()
        let a = KeyboardKey.from(wireCode: "KeyA")!
        #expect(input.key(a, modifiers: [.command, .shift], duration: 0))
        #expect(input.key(a, modifiers: [], duration: 0.5))
        #expect(presses.keys.map(\.0) == [HIDUsage(page: 7, usage: 4), HIDUsage(page: 7, usage: 4)])
        // Held in a fixed order, so a chord always presses the same way.
        #expect(presses.keys.map(\.1) == [
            [HIDUsage(page: 7, usage: 0xE3), HIDUsage(page: 7, usage: 0xE1)], [],
        ])
        // A keystroke's default hold is the panel's 100 ms tap.
        #expect(presses.keys.map(\.2) == [0.1, 0.5])
        verify(touches.key).key(.any, modifiers: .any, duration: .any).called(0)
    }

    @Test func `should fail a keystroke when the guest refuses the key`() {
        let (input, _, _) = make(refusing: true)
        #expect(input.key(KeyboardKey.from(wireCode: "KeyA")!, modifiers: [], duration: 0) == false)
    }
}
