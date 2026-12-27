import BaguetteDevice
import Foundation

/// A foldable's input: touches go to the lit panel's digitizer as on any
/// phone, while the hardware keys go to the guest the way Device Hub
/// presses them (`DeviceKeys`). On iPhone Duo the legacy button path
/// reaches backboardd but on a touchscreen service, which SpringBoard
/// ignores; Device Hub's own `mainScreenButtons` service is what it
/// listens to, and the keys it sends are the ones below.
struct FoldableInput: HID, Hand {
    let touches: any HID & Hand
    let keys: any DeviceKeys

    /// The device's buttons: its body's and sleep/wake pressed as Device Hub
    /// presses them (`ButtonUsage.deviceHub`; sleep/wake is the same
    /// consumer `Power` usage as the side button), then the panel's toolbar.
    var buttons: ButtonLayout {
        let body: [any Button] = ButtonUsage.deviceHub.map {
            DeviceHubButton(name: $0.name, placement: .body, usage: $0.usage, keys: keys)
        }
        let lock = DeviceHubButton(name: "lock", placement: .toolbar, usage: HIDUsage(page: 12, usage: 0x30), keys: keys)
        let toolbar = touches.buttons.buttons.filter { $0.placement == .toolbar && $0.name != lock.name }
        return ButtonLayout(body + [lock] + toolbar)
    }

    func tap(at point: Point, size: Size, duration: Double, edge: DeviceEdge?) -> Bool {
        touches.tap(at: point, size: size, duration: duration, edge: edge)
    }

    func swipe(from start: Point, to end: Point, size: Size, duration: Double) -> Bool {
        touches.swipe(from: start, to: end, size: size, duration: duration)
    }

    func touch1(phase: GesturePhase, at point: Point, size: Size, edge: DeviceEdge?) -> Bool {
        touches.touch1(phase: phase, at: point, size: size, edge: edge)
    }

    func touch2(phase: GesturePhase, first: Point, second: Point, size: Size) -> Bool {
        touches.touch2(phase: phase, first: first, second: second, size: size)
    }

    /// A keystroke's hold when the caller names none: the panel's tap.
    static let keystroke: TimeInterval = 0.1

    /// iPhone Duo drops the Indigo keyboard message whichever panel it
    /// addresses; a key on the guest's buttons service types.
    func key(_ key: KeyboardKey, modifiers: Set<KeyModifier>, duration: Double) -> Bool {
        let held = modifiers.sorted { $0.rawValue < $1.rawValue }.map(\.hidUsage)
        do {
            try keys.press(key.hidUsage, holding: held, hold: duration > 0 ? duration : Self.keystroke)
            return true
        } catch {
            log("[keys] key \(key.hidUsage.usage) failed: \(error)")
            return false
        }
    }

    var hasWheel: Bool { touches.hasWheel }

    func scroll(deltaX: Double, deltaY: Double) -> Bool {
        touches.scroll(deltaX: deltaX, deltaY: deltaY)
    }

    func twoFingerPath(
        start1: Point, end1: Point, start2: Point, end2: Point, size: Size, duration: Double
    ) -> Bool {
        touches.twoFingerPath(
            start1: start1, end1: end1, start2: start2, end2: end2, size: size, duration: duration)
    }

    func fingers(from: [Point], to: [Point], size: Size, duration: Double) -> Bool {
        touches.fingers(from: from, to: to, size: size, duration: duration)
    }
}

/// A foldable's button pressed the way Device Hub presses it: its usage sent
/// to the guest's own buttons service (`DeviceKeys`), held a quarter second
/// unless the press asks for longer.
struct DeviceHubButton: Button {
    let name: String
    let placement: Placement
    let usage: HIDUsage
    let keys: any DeviceKeys

    /// Device Hub's hold: a quarter second between down and up.
    static let hold: TimeInterval = 0.25

    func press(holding hold: Hold) -> Bool {
        do {
            try keys.press(usage, holding: [], hold: hold.seconds > 0 ? hold.seconds : Self.hold)
            return true
        } catch {
            log("[keys] press \(name) failed: \(error)")
            return false
        }
    }
}
