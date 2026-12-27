import BaguetteDevice
import Foundation

/// One display plane backed by SimulatorKit ports + Connected Screens.
final class SimulatorKitDisplay: Display, @unchecked Sendable {
    let kind: DisplayKind
    private let udid: String
    private let deviceSetPath: String?
    private let host: any DeviceHost
    private let enumerateIO: () throws -> String
    private var lastObservation: (binding: DisplayBinding, multiplePanels: Bool)?
    private let hinge: any Hinge
    /// A foldable's hardware keys, when the guest tool is there to
    /// press them; see `FoldableInput`.
    private let keys: (any DeviceKeys)?
    /// The buttons on the device's body, each with the usage it sends.
    private let body: [ButtonUsage]
    /// Whether the guest's wheel works — see `SimulatorWheel`.
    private let wheel: Bool
    /// When set, the lit panel is this one and the hinge is not asked —
    /// see `Displays.panel(_:)`.
    private let pinnedPanel: IntegratedPanel?
    /// Sampled directly for an observation — see `observedBinding`.
    private let guestHinge: any Hinge
    /// A panel's live rotation, and its whole live screen, read from
    /// SimulatorKit's screen properties.
    private let readOrientation: (NSObject, UInt32) throws -> DeviceOrientation
    private let readScreen: (NSObject, UInt32, IntegratedPanel?) throws -> AXScreen
    private let environment: () -> [String: String]
    private let lock = NSLock()
    private var cached: DisplayBinding?

    init(
        kind: DisplayKind,
        udid: String,
        deviceSetPath: String? = nil,
        host: any DeviceHost,
        enumerateIO: @escaping () throws -> String,
        hinge: any Hinge,
        keys: (any DeviceKeys)? = nil,
        body: [ButtonUsage] = ButtonUsage.iOS,
        wheel: Bool = true,
        pinnedPanel: IntegratedPanel? = nil,
        rotates: Bool = true,
        guestHinge: (any Hinge)? = nil,
        readOrientation: ((NSObject, UInt32) throws -> DeviceOrientation)? = nil,
        readScreen: ((NSObject, UInt32, IntegratedPanel?) throws -> AXScreen)? = nil,
        environment: @escaping () -> [String: String] = { ProcessInfo.processInfo.environment }
    ) {
        self.kind = kind
        self.udid = udid
        self.deviceSetPath = deviceSetPath
        self.host = host
        self.enumerateIO = enumerateIO
        self.hinge = hinge
        self.keys = keys
        self.body = body
        self.wheel = wheel
        self.pinnedPanel = pinnedPanel
        self.guestHinge = guestHinge ?? CoreMotionHinge(udid: udid, deviceSetPath: deviceSetPath)
        self.readOrientation = readOrientation ?? (rotates
            ? SimulatorKitScreenOrientation.read(device:screenID:)
            : { _, _ in .portrait })
        self.readScreen = readScreen ?? {
            try SimulatorKitScreenOrientation.readScreen(device: $0, screenID: $1, panel: $2, rotates: rotates)
        }
        self.environment = environment
    }

    /// Binds the plane. On a foldable this also asks the hinge which
    /// panel is lit (~0.6 s through the guest); a single-panel device
    /// never pays that, since it has nothing to choose between.
    func resolve() throws -> DisplayBinding {
        let sized = try SimulatorKitFramebuffers.sizedFramebuffers(udid: udid, host: host)
        let screens = SimctlIOEnumerate.connectedScreens(from: try enumerateIO())
        let ports = FramebufferSnapshots.assigningScreenIds(
            ports: sized,
            screens: screens
        )
        let litPanel: IntegratedPanel = pinnedPanel
            ?? (IntegratedPanels.several(in: sized) ? hinge.litPanel : .primary)
        let binding = try ConnectedScreens.binding(kind: kind, ports: ports, litPanel: litPanel)
        lock.lock()
        cached = binding
        lock.unlock()
        return binding
    }

    /// The panel an observation is read from, as a binding plus the
    /// `AXScreen` that describes it. Reads the connected screens afresh
    /// and, on a foldable, samples the guest hinge directly: a shared
    /// hinge watch can hold a stale value, and an observation that
    /// names the wrong panel would send input to the dark one.
    private func observedBinding() throws -> (binding: DisplayBinding, screen: AXScreen, multiplePanels: Bool) {
        guard kind == .phone, pinnedPanel == nil,
            let device = host.resolveDevice(udid: udid)
        else { throw ObservedScreenError.unavailable }
        let ports = try SimulatorKitFramebuffers.sizedFramebuffers(udid: udid, host: host)
        let screens = SimctlIOEnumerate.connectedScreens(from: try enumerateIO())
        let multiple = screens.filter { $0.screenType == .integrated }.count > 1
        // The device's own answer first; the angle, sampled from the
        // guest rather than a shared watch, only when it can't say.
        let lit = multiple ? (hinge.presentingPanel() ?? guestHinge.angle()?.litPanel) : nil
        let observed = try ConnectedScreens.observedPhone(ports: ports, screens: screens, litPanel: lit)
        let binding = observed.binding
        guard let points = binding.pointSize(scale: observed.scale) else {
            throw ObservedScreenError.unavailable
        }
        let orientation = try readOrientation(device, binding.connectedScreenId)
        return (
            binding,
            AXScreen(
                width: points.width, height: points.height, orientation: orientation,
                target: ScreenTarget(
                    screenId: binding.connectedScreenId, litPanel: binding.panel, pixelSize: binding.size)
            ), observed.multiplePanels
        )
    }

    func observedScreen() throws -> AXScreen {
        let observed = try observedBinding()
        lock.lock()
        lastObservation = (observed.binding, observed.multiplePanels)
        lock.unlock()
        return observed.screen
    }

    /// The screen read again after an observation, for the check that a
    /// result still describes it. Falls back to a full observation when
    /// there is none to compare with.
    func recheckedScreen() throws -> AXScreen {
        lock.lock()
        let last = lastObservation
        lock.unlock()
        guard let last else { return try observedScreen() }
        return try ScreenRecheck.read(
            multiplePanels: last.multiplePanels,
            observe: { try observedScreen() },
            live: {
                guard let device = host.resolveDevice(udid: udid) else { throw ObservedScreenError.unavailable }
                return try readScreen(device, last.binding.connectedScreenId, last.binding.panel)
            })
    }

    /// Input pinned to the screen `expected` describes. The binding is
    /// resolved once and never re-derived for a contact that is already
    /// down; the guard decides before each `down` and `move` whether a
    /// fresh observation still matches.
    func input(expected: ExpectedScreen) throws -> (input: any HID, screenGuard: InputScreenGuard) {
        let observed = try observedBinding()
        try expected.requireMatches(observed.screen)
        let screenGuard = InputScreenGuard(expected: expected) { [self] in
            // Only a foldable can light another panel, and only the full
            // observation (hinge sample included) sees that happen.
            if observed.multiplePanels { return try observedScreen() }
            guard let device = host.resolveDevice(udid: udid) else { throw ObservedScreenError.unavailable }
            // A single panel cannot change identity, so its live screen
            // properties answer a move without a `simctl` round-trip.
            return try readScreen(device, observed.binding.connectedScreenId, observed.binding.panel)
        }
        let target =
            observed.multiplePanels
            ? IndigoHIDTouchTarget.panel(screenId: observed.binding.connectedScreenId)
            : IndigoHIDTouchTarget.phone
        let touches = IndigoHIDInput(
            udid: udid, host: host, touchTarget: target, plane: kind, screenGuard: screenGuard, body: body,
            wheel: wheel)
        guard observed.multiplePanels, let keys else { return (touches, screenGuard) }
        return (FoldableInput(touches: touches, keys: keys), screenGuard)
    }

    func screen() -> any Screen {
        // Prefer a fresh resolve; fall back to the last successful
        // binding so a transient probe miss after bind() doesn't open
        // an unbound phone stream under a CarPlay label.
        let binding = (try? resolve()) ?? cachedBinding()
        return SimulatorKitScreen(udid: udid, host: host, binding: binding)
    }

    /// Input for this plane.
    ///
    /// A target is a **registration** — the key some create-service
    /// message stored a service under — so nothing about it goes stale
    /// and it is not re-derived per gesture. (There was a version that
    /// did, putting a `simctl io enumerate` subprocess in front of every
    /// move of a drag. It is gone.) Dispatching to a panel that has since
    /// detached is harmless: the service stays registered and the event
    /// lands nowhere. Only an *unregistered* target kills the guest, and
    /// this cannot produce one: the built-in slot is always there, and a
    /// panel id only comes from a Connected Screens record marked
    /// Integrated.
    ///
    /// Which registration the phone plane addresses depends on how many
    /// panels the device has — see `boundPanelScreenId`.
    ///
    /// On a foldable the hardware keys go to the guest as well — the
    /// legacy press lands on a touchscreen service there and SpringBoard
    /// ignores it — so the panel's input is wrapped in `FoldableInput`.
    func input() -> any HID {
        let panel = boundPanelScreenId()
        let target = DisplayTouchTarget.resolve(
            kind: kind,
            connectedScreenId: panel,
            derive: { _ in nil },
            override: DisplayTouchTarget.parseOverride(
                environment()["BAGUETTE_CARPLAY_TARGET"]
            )
        ) ?? IndigoHIDTouchTarget.phone
        let touches = IndigoHIDInput(
            udid: udid, host: host, touchTarget: target, plane: kind, body: body, wheel: wheel)
        guard panel != nil, let keys else { return touches }
        return FoldableInput(touches: touches, keys: keys)
    }

    /// The phone plane's panel, when the device has more than one.
    ///
    /// A foldable's panels are all created built-in, and they share the
    /// built-in digitizer slot `0x32` — last one created owns it, which
    /// on iPhone Duo is the unfolded panel. Only there is the *lit*
    /// panel's own registration worth the round-trips (`simctl io
    /// enumerate` ~130 ms, the hinge ~300 ms). One panel — every other
    /// device — is answered by the in-process port walk alone and keeps
    /// the slot, so a one-shot tap pays nothing new.
    private func boundPanelScreenId() -> UInt32? {
        guard kind == .phone,
              let sized = try? SimulatorKitFramebuffers.sizedFramebuffers(udid: udid, host: host),
              IntegratedPanels.several(in: sized),
              let binding = try? resolve()
        else { return nil }
        return binding.connectedScreenId
    }

    private func cachedBinding() -> DisplayBinding? {
        lock.lock()
        defer { lock.unlock() }
        return cached
    }
}
