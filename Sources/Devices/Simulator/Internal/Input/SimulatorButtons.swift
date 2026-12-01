import BaguetteDevice
import Foundation

/// A button on a simulator's body: pressing it sends its HID usage down,
/// held, up, on the surface's touch target — what the device's own button
/// sends (`ButtonUsage`).
struct HIDButton: Button {
    let name: String
    let usage: HIDUsage
    let input: IndigoHIDInput
    var placement: Placement { .body }

    func press(holding hold: Hold) -> Bool {
        input.press(usage, named: name, holding: hold)
    }
}

/// A button the simulator presses with a button message of its own
/// (`IndigoHIDMessageForButton`): Home, sleep/wake, the on-screen
/// keyboard's toggle. Found in the toolbar.
struct IndigoButton: Button {
    let name: String
    let code: UInt32
    let input: IndigoHIDInput
    var placement: Placement { .toolbar }

    func press(holding hold: Hold) -> Bool {
        input.pressButtonMessage(code, named: name, holding: hold)
    }
}

/// A button that presses another twice, ~150 ms apart — the app switcher is
/// Home pressed twice. SpringBoard listens to the home button's message
/// whether or not the device has one, so a Face ID iPhone gets there too
/// (idb's FBSimulatorPurpleHID recipe). A first press that fails isn't
/// followed by a second.
struct DoublePress: Button {
    let name: String
    let of: any Button
    let input: IndigoHIDInput
    var placement: Placement { .toolbar }

    func press(holding hold: Hold) -> Bool {
        guard of.press(holding: hold) else { return false }
        input.pause(150_000)
        return of.press(holding: hold)
    }
}

/// A button that swipes in from an edge of the screen: an edge-flagged drag
/// the system gesture recognizer routes, so the app in front never sees it.
struct EdgeSwipe: Button {
    let name: String
    let stroke: EdgeStroke
    let input: IndigoHIDInput
    var placement: Placement { .toolbar }

    /// Its pace is the stroke's; the hold doesn't apply.
    func press(holding hold: Hold) -> Bool {
        input.swipe(stroke)
    }
}

/// One edge-flagged drag, in fractions of the screen: where it starts and
/// ends, how many moves at what pace, and how long it dwells before it
/// lifts — iOS reads a dwell at the bottom edge as App Switcher, not Home.
/// Each measured on iPhone 17 Pro Max / iOS 26.4.
struct EdgeStroke: Equatable, Sendable {
    let from, to: CGPoint
    let steps: Int
    let stepMs: UInt32
    let dwellMs: UInt32
    let edge: IOHIDDigitizerDispatch.Edge

    /// A fast flick up from the home indicator to ~mid screen.
    static let toHome = EdgeStroke(
        from: CGPoint(x: 0.5, y: 0.998), to: CGPoint(x: 0.5, y: 0.30),
        steps: 12, stepMs: 16, dwellMs: 0, edge: .bottom)
    /// A slow drag up that settles below y≈0.6 for more than ~500 ms.
    static let toAppSwitcher = EdgeStroke(
        from: CGPoint(x: 0.5, y: 0.998), to: CGPoint(x: 0.5, y: 0.58),
        steps: 30, stepMs: 35, dwellMs: 900, edge: .bottom)
    /// Down from the top-left, the camera side of the dynamic island.
    static let toLockScreen = EdgeStroke(
        from: CGPoint(x: 0.25, y: 0.002), to: CGPoint(x: 0.25, y: 0.55),
        steps: 24, stepMs: 25, dwellMs: 0, edge: .top)
    /// Down from the top-right, the battery side.
    static let toNotificationCenter = EdgeStroke(
        from: CGPoint(x: 0.75, y: 0.002), to: CGPoint(x: 0.75, y: 0.55),
        steps: 24, stepMs: 25, dwellMs: 0, edge: .top)
}
