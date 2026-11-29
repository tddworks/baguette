import BaguetteDevice

/// An `HID` that only touches: presses, keys and scrolls are refused rather
/// than dropped, so the wire answers `{"ok":false}`.
struct TouchOnly: HID {
    let touch: any Touch

    func tap(at point: Point, size: Size, duration: Double, edge: DeviceEdge?) -> Bool {
        touch.tap(at: point, size: size, duration: duration, edge: edge)
    }
    func swipe(from start: Point, to end: Point, size: Size, duration: Double) -> Bool {
        touch.swipe(from: start, to: end, size: size, duration: duration)
    }
    func touch1(phase: GesturePhase, at point: Point, size: Size, edge: DeviceEdge?) -> Bool {
        touch.touch1(phase: phase, at: point, size: size, edge: edge)
    }
    func touch2(phase: GesturePhase, first: Point, second: Point, size: Size) -> Bool {
        touch.touch2(phase: phase, first: first, second: second, size: size)
    }
    func twoFingerPath(start1: Point, end1: Point, start2: Point, end2: Point, size: Size, duration: Double) -> Bool {
        touch.twoFingerPath(start1: start1, end1: end1, start2: start2, end2: end2, size: size, duration: duration)
    }
    /// The car has no buttons baguette can press: its own controls sit
    /// outside the streamed screen.
    var available: Set<DeviceButton> { [] }
    func button(_ button: DeviceButton, duration: Double) -> Bool { false }
    func key(_ key: KeyboardKey, modifiers: Set<KeyModifier>, duration: Double) -> Bool { false }
    func scroll(deltaX: Double, deltaY: Double) -> Bool { false }
}
