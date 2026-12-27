import BaguetteDevice
import Foundation

/// Production `Input` — dispatches gestures into SimulatorKit's host-HID
/// pipeline using the 9-arg `IndigoHIDMessageForMouseNSEvent` recipe
/// (Xcode 26 preview-kit, verified on iOS 26.4) for two fingers, real
/// `IOHIDEvent` digitizer touches for one, and button / HID-usage messages
/// for its buttons (`buttons`, each pressing itself through it) and keys.
///
/// It decides; the `IndigoChannel` only builds and sends: which messages a
/// gesture becomes, in what order, with which waits between them, in which
/// coordinates (device points divided by size, clamped to the screen), and
/// what happens when one cannot be built or delivered — a contact that went
/// down is always lifted.
///
/// One instance per simulator. Warm-up runs lazily on first dispatch
/// (creates pointer + mouse services) and stays warm for the instance's
/// lifetime; deinit releases the services.
final class IndigoHIDInput: HID, Hand, @unchecked Sendable {
    private let udid: String
    private let host: any DeviceHost
    /// Digitizer routing target for this input surface. Phone defaults
    /// to `IndigoHIDTouchTarget.phone`; CarPlay callers inject
    /// `IndigoHIDTouchTarget.carPlay`. Both are constants naming a
    /// service something created — never anything derived from a screen.
    let touchTarget: UInt32
    /// Which plane this input drives. Only used to decide whether the
    /// guest must be asked to build a digitizer first — see
    /// `warmServices`.
    private let plane: DisplayKind
    private let screenGuard: InputScreenGuard?
    /// The buttons on the device's body, each with the usage it sends.
    private let body: [ButtonUsage]
    /// Whether the guest takes `IndigoHIDMessageForScrollEvent`; see
    /// `SimulatorWheel`. When it doesn't, none is ever sent.
    let hasWheel: Bool
    private let channel: any IndigoChannel
    /// Sleeps for the given microseconds — `usleep` outside tests.
    private let wait: (UInt32) -> Void

    private var connected = false
    private let lock = NSLock()

    // Mouse-event wire constants — kept private; the user never sees these.
    private static let nsEventDown: UInt32 = 1
    private static let nsEventUp: UInt32 = 2
    private static let nsEventDragged: UInt32 = 6
    private static let dirDown: UInt32 = 1
    private static let dirMove: UInt32 = 0
    private static let dirUp: UInt32 = 2

    convenience init(
        udid: String, host: any DeviceHost,
        touchTarget: UInt32 = IndigoHIDTouchTarget.phone,
        plane: DisplayKind = .phone,
        screenGuard: InputScreenGuard? = nil,
        body: [ButtonUsage] = ButtonUsage.iOS,
        wheel: Bool = true
    ) {
        self.init(
            udid: udid, host: host, touchTarget: touchTarget, plane: plane, screenGuard: screenGuard, body: body,
            wheel: wheel, channel: SimulatorKitIndigoChannel(), wait: { usleep($0) })
    }

    init(
        udid: String, host: any DeviceHost,
        touchTarget: UInt32 = IndigoHIDTouchTarget.phone,
        plane: DisplayKind = .phone,
        screenGuard: InputScreenGuard? = nil,
        body: [ButtonUsage] = ButtonUsage.iOS,
        wheel: Bool = true,
        channel: any IndigoChannel, wait: @escaping (UInt32) -> Void
    ) {
        self.udid = udid
        self.host = host
        self.touchTarget = touchTarget
        self.plane = plane
        self.screenGuard = screenGuard
        self.body = body
        hasWheel = wheel
        self.channel = channel
        self.wait = wait
    }

    deinit {
        guard connected else { return }
        let teardown = InputTeardown.forPlane(plane)
        if teardown.releasesPointer {
            _ = channel.send(.removePointerService)
        }
        // The external digitizer stays registered — see `InputTeardown`.
        // An earlier version removed it here, reasoning that a digitizer
        // outliving its display leaves the next session a target
        // addressing nothing. It has the ownership backwards: the host
        // brought that display up and is still using it, so removing the
        // service left a CarPlay window on screen that nothing could
        // touch, and turned target 1 into the unregistered kind that
        // kills the guest.
        if teardown.releasesExternalDigitizer, plane.needsExternalDigitizer {
            _ = channel.send(.removeCarPlayService)
        }
    }

    // MARK: - Touch

    func tap(at point: Point, size: Size, duration: Double, edge: DeviceEdge?) -> Bool {
        guard ensureWarm() else { return false }
        // Built as an IOHIDEvent digitizer parent + finger child, run
        // through the trackpad-from-HIDEventRef wrapper, target + edge
        // slots patched. Bypasses the iOS 26 / Xcode 26 mouse-event
        // regression where 9-arg `IndigoHIDMessageForMouseNSEvent` taps
        // either get misinterpreted as Home gestures or silently drop.
        // See `IOHIDDigitizerDispatch` for the full recipe.
        let at = normalise(point, in: size)
        let edge = IOHIDDigitizerDispatch.Edge.from(edge)
        let id = nextTouchIdentifier()
        let pressed = touch(at, identifier: id, phase: .down, edge: edge)
        if pressed {
            wait(UInt32(max(0.02, duration > 0 ? duration : 0.05) * 1_000_000))
        }
        let released = touch(at, identifier: id, phase: .up, edge: edge)
        return pressed && released
    }

    func swipe(from start: Point, to end: Point, size: Size, duration: Double) -> Bool {
        guard ensureWarm() else { return false }
        let total = duration > 0 ? duration : 0.25
        let steps = FingerPace.moves(from: start, to: end, duration: total)
        let stepMs = UInt32((total * 1000) / Double(steps + 2))
        return stroke(
            from: normalise(start, in: size), to: normalise(end, in: size),
            steps: steps, stepMs: max(8, stepMs), dwellMs: 0, edge: .none)
    }

    /// Several fingers as one digitizer touch, each with its own identity from
    /// down to up, paced as a swipe is: no finger strides over ten points between
    /// moves, and moves come no faster than every 8 ms. A move that isn't delivered
    /// stops the movement; the fingers still lift where they reached.
    func fingers(from: [Point], to: [Point], size: Size, duration: Double) -> Bool {
        guard !from.isEmpty, from.count == to.count, ensureWarm() else { return false }
        let total = duration > 0 ? duration : 0.25
        let steps = zip(from, to).map { FingerPace.moves(from: $0, to: $1, duration: total) }.max() ?? 1
        let stepUs = UInt32(max(8, Int((total * 1000) / Double(steps + 2)))) * 1000
        let ids = from.map { _ in nextTouchIdentifier() }
        let start = from.map { normalise($0, in: size) }, end = to.map { normalise($0, in: size) }
        func at(_ t: Double) -> [CGPoint] {
            zip(start, end).map { CGPoint(x: $0.x + ($1.x - $0.x) * t, y: $0.y + ($1.y - $0.y) * t) }
        }
        func send(_ points: [CGPoint], _ phase: IOHIDDigitizerDispatch.Phase) -> Bool {
            guard screenGuard?.allows(phase == .up ? .up : .move) != false else { return false }
            return channel.send(.fingers(points, identifiers: ids, phase: phase, target: touchTarget)) == .delivered
        }
        var ok = send(start, .down)
        var reached = start
        if ok {
            for i in 1...steps {
                wait(stepUs)
                reached = at(Double(i) / Double(steps))
                ok = send(reached, .move)
                if !ok { break }
            }
        }
        wait(stepUs)
        let lifted = send(reached, .up)
        return ok && lifted
    }

    func touch1(
        phase: GesturePhase, at point: Point, size: Size,
        edge: DeviceEdge?
    ) -> Bool {
        guard ensureWarm() else { return false }
        let dispatchPhase: IOHIDDigitizerDispatch.Phase
        switch phase {
        case .down: dispatchPhase = .down
        case .move: dispatchPhase = .move
        case .up: dispatchPhase = .up
        }
        // touch1 streaming uses a sticky identifier so iOS sees
        // one continuous touch sequence across the down/move/up
        // chain. The identifier is reset on `down` and reused
        // until `up`.
        if phase == .down { stickyTouchIdentifier = nextTouchIdentifier() }
        let id = stickyTouchIdentifier ?? nextTouchIdentifier()
        return touch(
            normalise(point, in: size), identifier: id, phase: dispatchPhase,
            edge: IOHIDDigitizerDispatch.Edge.from(edge))
    }

    func touch2(phase: GesturePhase, first: Point, second: Point, size: Size) -> Bool {
        // Two-finger streaming kept on the legacy mouse-event
        // signature for now — pinch/pan continue to work via the
        // existing path (they use coincident-finger streaming
        // which the digitizer recipe doesn't model yet).
        guard ensureWarm() else { return false }
        let (et, dir) = mouseEvent(for: phase)
        return sendMouse(p1: first, p2: second, eventType: et, direction: dir, size: size)
    }

    func twoFingerPath(
        start1: Point, end1: Point,
        start2: Point, end2: Point,
        size: Size, duration: Double
    ) -> Bool {
        guard ensureWarm() else { return false }
        let total = duration > 0 ? duration : 0.6
        let steps = 10
        let stepUs = UInt32((total / Double(steps + 2)) * 1_000_000)

        var ok = sendMouse(p1: start1, p2: start2, eventType: Self.nsEventDown, direction: Self.dirDown, size: size)
        var last1 = start1
        var last2 = start2
        if ok {
            for i in 1...steps {
                let t = Double(i) / Double(steps)
                last1 = Point(x: start1.x + (end1.x - start1.x) * t, y: start1.y + (end1.y - start1.y) * t)
                last2 = Point(x: start2.x + (end2.x - start2.x) * t, y: start2.y + (end2.y - start2.y) * t)
                wait(stepUs)
                ok = sendMouse(
                    p1: last1, p2: last2, eventType: Self.nsEventDragged, direction: Self.dirMove, size: size)
                if !ok { break }
            }
        }
        let released = sendMouse(p1: last1, p2: last2, eventType: Self.nsEventUp, direction: Self.dirUp, size: size)
        return ok && released
    }

    /// Monotonic per-instance touch identifier. iOS uses the
    /// identifier to thread a touch sequence through the HID
    /// stack; reusing one across distinct touches confuses the
    /// recogniser. We reset to 1 on overflow rather than wrapping.
    private var touchIdentifierCounter: UInt32 = 0
    private var stickyTouchIdentifier: UInt32?
    private func nextTouchIdentifier() -> UInt32 {
        touchIdentifierCounter &+= 1
        if touchIdentifierCounter == 0 { touchIdentifierCounter = 1 }
        return touchIdentifierCounter
    }

    // MARK: - Buttons

    /// The device's buttons: its body's, each its HID usage on this surface,
    /// then the toolbar's — what iOS reaches without a drawn button, the
    /// way SpringBoard is reached for it: the home button's message, two of
    /// them for the app switcher, an edge-flagged drag for the swipes.
    var buttons: ButtonLayout {
        let home = IndigoButton(name: "home", code: LegacyButton.home, input: self)
        return ButtonLayout(body.map { HIDButton(name: $0.name, usage: $0.usage, input: self) } + [
            home,
            IndigoButton(name: "lock", code: LegacyButton.lock, input: self),
            IndigoButton(name: "software-keyboard", code: LegacyButton.softwareKeyboard, input: self),
            DoublePress(name: "app-switcher", of: home, input: self),
            EdgeSwipe(name: "swipe-to-home", stroke: .toHome, input: self),
            EdgeSwipe(name: "swipe-to-app-switcher", stroke: .toAppSwitcher, input: self),
            EdgeSwipe(name: "pull-down-to-lock-screen", stroke: .toLockScreen, input: self),
            EdgeSwipe(name: "pull-down-to-notification-center", stroke: .toNotificationCenter, input: self),
        ])
    }

    /// `usage` down, held, up, on this surface's target.
    func press(_ usage: HIDUsage, named name: String, holding hold: Hold) -> Bool {
        guard ensureWarm() else { return false }
        trace("[hid] press \(name) page=\(usage.page) usage=\(usage.usage) hold=\(hold.microseconds)us")
        return press(
            name,
            down: .usage(usage, operation: 1, target: touchTarget),
            up: .usage(usage, operation: 2, target: touchTarget), holdUs: hold.microseconds)
    }

    /// The simulator's own button message `code`, down, held, up.
    func pressButtonMessage(_ code: UInt32, named name: String, holding hold: Hold) -> Bool {
        guard ensureWarm() else { return false }
        trace("[hid] press \(name) via legacy arg0=\(code) target=\(hex(LegacyButton.target)) hold=\(hold.microseconds)us")
        // Release — direction 2; 0 crashes backboardd on iOS 26.4.
        return press(
            name,
            down: .button(code: code, direction: 1, target: LegacyButton.target),
            up: .button(code: code, direction: 2, target: LegacyButton.target), holdUs: hold.microseconds)
    }

    /// An edge-flagged drag the system gesture recognizer routes.
    func swipe(_ edgeStroke: EdgeStroke) -> Bool {
        guard ensureWarm() else { return false }
        return stroke(
            from: edgeStroke.from, to: edgeStroke.to, steps: edgeStroke.steps, stepMs: edgeStroke.stepMs,
            dwellMs: edgeStroke.dwellMs, edge: edgeStroke.edge)
    }

    /// Sleep between two presses — `usleep` outside tests.
    func pause(_ microseconds: UInt32) { wait(microseconds) }

    /// `IndigoHIDMessageForButton`'s arg0 per button; the 3rd arg is a
    /// routing target on iOS 26.4 (0x33 = digitizer), not a timestamp
    /// despite a `UInt64` slot in some headers.
    private enum LegacyButton {
        static let home: UInt32 = 0x0
        static let lock: UInt32 = 0x1
        /// SimulatorHID maps button 1008 to the consumer Eject key.
        static let softwareKeyboard: UInt32 = 1008
        static let target: UInt32 = 0x33
    }

    /// Down, hold, up. A press that could not even be built is not
    /// released; one that was built is, whether or not it was delivered.
    private func press(_ name: String, down: IndigoMessage, up: IndigoMessage, holdUs: UInt32) -> Bool {
        let downSent = channel.send(down)
        guard downSent.built else {
            log("[hid] press \(name) — down message \(downSent == .unavailable ? "builder unresolved" : "build returned nil")")
            return false
        }
        let pressed = downSent == .delivered
        if pressed { wait(holdUs) }
        let upSent = channel.send(up)
        guard upSent.built else {
            log("[hid] press \(name) — up message build returned nil")
            return false
        }
        return pressed && upSent == .delivered
    }

    // MARK: - Key

    func key(_ key: KeyboardKey, modifiers: Set<KeyModifier>, duration: Double) -> Bool {
        guard ensureWarm() else { return false }
        return IndigoKeystroke(channel: channel, wait: wait)
            .press(key, modifiers: modifiers, holding: Hold(seconds: duration), on: touchTarget)
    }

    // MARK: - Scroll

    func scroll(deltaX: Double, deltaY: Double) -> Bool {
        guard hasWheel, screenGuard?.allows(.move) != false, ensureWarm() else { return false }
        return channel.send(.scroll(deltaX: deltaX, deltaY: deltaY, target: touchTarget)) == .delivered
    }

    // MARK: - one finger, on the digitizer

    /// One digitizer event, unless the screen changed under a contact
    /// that is going down or moving. A lift always goes through.
    private func touch(
        _ point: CGPoint, identifier: UInt32, phase: IOHIDDigitizerDispatch.Phase,
        edge: IOHIDDigitizerDispatch.Edge
    ) -> Bool {
        guard screenGuard?.allows(phase == .up ? .up : .move) != false else { return false }
        let message = IndigoMessage.touch(
            point, identifier: identifier, phase: phase, edge: edge, target: touchTarget)
        return channel.send(message) == .delivered
    }

    /// A continuous one-finger drag from `start` to `end` over `steps`
    /// interpolated moves. `dwellMs` holds the finger at the endpoint
    /// before lift — iOS uses dwell to discriminate Home from App
    /// Switcher when `edge == .bottom`. A failed move stops the drag; the
    /// finger still lifts where it reached.
    private func stroke(
        from start: CGPoint, to end: CGPoint,
        steps: Int, stepMs: UInt32, dwellMs: UInt32,
        edge: IOHIDDigitizerDispatch.Edge
    ) -> Bool {
        let id = nextTouchIdentifier()
        var ok = touch(start, identifier: id, phase: .down, edge: edge)
        var lastPoint = start
        if ok {
            for i in 1...steps {
                wait(stepMs * 1000)
                let t = Double(i) / Double(steps)
                lastPoint = CGPoint(
                    x: start.x + (end.x - start.x) * t,
                    y: start.y + (end.y - start.y) * t)
                ok = touch(lastPoint, identifier: id, phase: .move, edge: edge)
                if !ok { break }
            }
        }
        if ok && dwellMs > 0 {
            let pulses = max(1, Int(dwellMs / 50))
            for _ in 0..<pulses {
                ok = touch(lastPoint, identifier: id, phase: .move, edge: edge)
                if !ok { break }
                wait(50_000)
            }
        }
        if ok { wait(stepMs * 1000) }
        let released = touch(lastPoint, identifier: id, phase: .up, edge: edge)
        return ok && released
    }

    // MARK: - two fingers, on the 9-arg mouse event

    private func mouseEvent(for phase: GesturePhase) -> (UInt32, UInt32) {
        switch phase {
        case .down: return (Self.nsEventDown, Self.dirDown)
        case .move: return (Self.nsEventDragged, Self.dirMove)
        case .up: return (Self.nsEventUp, Self.dirUp)
        }
    }

    /// Build + dispatch one mouse event. Retries on the 2-finger settle
    /// window — the builder returns nil for ~50ms after a 2-finger
    /// mouseDown, so the first one or two moves of a fresh 2-finger
    /// gesture transiently fail. 12 attempts × 5ms = 60ms covers the
    /// settle window without perceptible latency.
    private func sendMouse(
        p1: Point, p2: Point?,
        eventType: UInt32, direction: UInt32,
        size: Size
    ) -> Bool {
        guard screenGuard?.allows(eventType == Self.nsEventUp ? .up : .move) != false else { return false }
        let message = IndigoMessage.mouse(
            first: normalise(p1, in: size), second: p2.map { normalise($0, in: size) },
            target: touchTarget, eventType: eventType, direction: direction, size: size)
        for _ in 0..<(p2 != nil ? 12 : 3) {
            switch channel.send(message) {
            case .delivered: return true
            case .undelivered, .unavailable: return false
            case .unbuilt: wait(5_000)
            }
        }
        return false
    }

    /// Device points to fractions of the screen, clamped to it.
    private func normalise(_ point: Point, in size: Size) -> CGPoint {
        CGPoint(x: clamp01(point.x / size.width), y: clamp01(point.y / size.height))
    }

    private func clamp01(_ v: Double) -> Double {
        v < 0 ? 0 : (v > 1 ? 1 : v)
    }

    // MARK: - warm-up

    /// Lazy connect + warm. Synchronised because gestures might come from
    /// multiple threads in a streaming session.
    private func ensureWarm() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if connected { return true }
        guard let device = host.resolveDevice(udid: udid), channel.connect(to: device) else { return false }
        // Fail closed. If this plane needs a digitizer and the guest
        // could not be told to build one, every gesture that follows
        // would address a target no service registered — and
        // `SimHIDVirtualServiceManager` answers that by throwing, which
        // takes `backboardd` and SpringBoard with it. A dead pane beats
        // a dead simulator.
        guard warmServices() else { return false }
        connected = true
        return true
    }

    /// Returns false when this plane cannot be safely dispatched to.
    private func warmServices() -> Bool {
        // A service SimulatorKit cannot build is skipped; one it built
        // but could not deliver stops the warm-up.
        for service in [IndigoMessage.createPointerService, .createMouseService] {
            switch channel.send(service) {
            case .delivered: wait(20_000)
            case .undelivered: return false
            case .unbuilt, .unavailable: continue
            }
        }
        // An external plane's digitizer does not exist until the guest
        // is told to build one. Without this, `IndigoHIDTouchTarget.carPlay`
        // addresses nothing, and dispatching to it takes `backboardd`
        // down — SpringBoard and any CarPlay session with it.
        // Simulator.app creates the service before it ever sends a
        // touch; so do we.
        //
        // The phone is skipped: its digitizer is part of the device, and
        // asking for a second one is its own kind of wrong.
        guard plane.needsExternalDigitizer else { return true }
        // `true` = hasTouchScreen, read off Simulator.app's starkConfig
        // at its own call site. Nothing reaches here without wanting
        // touch, so a knob-only head unit is not a case we have.
        switch channel.send(.createCarPlayService(hasTouchScreen: true)) {
        case .unavailable:
            logErr(
                "[hid] CreateCarPlayService missing — refusing to dispatch to \(hex(touchTarget)); "
                    + "no service would be registered there and the guest throws on unknown targets")
            return false
        case .unbuilt:
            logErr("[hid] CreateCarPlayService returned no message — refusing to dispatch")
            return false
        case .undelivered:
            return false
        case .delivered:
            wait(20_000)
            trace("[hid] carplay digitizer registered at \(hex(touchTarget))")
            return true
        }
    }

    private func hex(_ value: UInt32) -> String { "0x" + String(value, radix: 16) }
}
