import BaguetteDevice
import Foundation

/// A simulator, as a `Device`: its identity in the words every family
/// shares, and every role it plays registered as an ability. This is the
/// one place deciding what the simulator family can do.
///
/// An adapter rather than a conformance because `Simulator.state` and
/// `Device.state` are different words for the same fact; it goes away
/// once nothing asks a `Simulator` for a role directly.
struct SimulatorDevice: Device {
    private let simulator: any Simulator

    init(_ simulator: any Simulator) {
        self.simulator = simulator
    }

    var id: DeviceID { DeviceID(simulator.udid) }
    var name: String { simulator.name }
    var state: DeviceState { simulator.state.deviceState }

    var kind: DeviceKind {
        DeviceKind(
            platform: DeviceKind.Platform(runtime: simulator.runtime),
            reality: .simulated,
            model: simulator.deviceTypeName,
            os: simulator.runtime.isEmpty ? nil : simulator.runtime)
    }

    var abilities: Abilities {
        let sim = simulator
        var abilities = Abilities(device: sim.name)
        abilities.register(.power) { SimulatorPower(simulator: sim) }
        abilities.register(.screen) { sim.screen() }
        let platform = DeviceKind.Platform(runtime: sim.runtime)
        let tv = platform == .tvOS
        let vision = platform == .visionOS
        if vision {
            // A Vision Pro answers gaze and pinch, not a finger: a touch on
            // 0x32 is ignored, and an iPhone's Home kills its backboardd.
            // Its Home on the Digital Crown's target, Device Hub's camera, and
            // its touch played by the wearer's gaze and hands — made once so
            // all ride one connection.
            let input = Once { sim.visionProInput() }
            abilities.register(.buttons) { input.value.buttons }
            abilities.register(.viewpoint) { input.value.viewpoint }
            // Its touch is the wearer's gaze and pinching hands.
            abilities.register(.touch) { input.value.hands }
        } else if tv {
            // An Apple TV has nothing to touch: its remote's buttons and a
            // keyboard, made once so both ride one connection. Nothing that
            // reaches an iPhone's input surface is registered — the tvOS
            // guest kills backboardd on an event for 0x32 or 0x33.
            let input = Once { sim.appleTVInput() }
            abilities.register(.buttons) { input.value.remote.buttons }
            abilities.register(.key) { input.value.keyboard }
            abilities.register(.typing) { KeystrokeTyping(key: input.value.keyboard) }
        } else {
            // One HID for the four input roles: a keystroke has to ride the
            // Indigo services a gesture warmed, never a second client of its own.
            let hid = Once { sim.input() }
            abilities.register(.touch) { hid.value }
            abilities.register(.hand, playedBy: .touch)
            abilities.register(.buttons) { hid.value.buttons }
            abilities.register(.key) { hid.value }
            if SimulatorWheel.works(on: sim.runtime) { abilities.register(.scroll) { hid.value } }
            abilities.register(.typing) { KeystrokeTyping(key: hid.value) }
            abilities.register(.displays) { sim.displays() }
            abilities.register(.hinge) { sim.hinge() }
            abilities.register(.carPlay) { sim.carPlay() }
        }
        abilities.register(.accessibility) { sim.accessibility() }
        abilities.register(.logs) { sim.logs() }
        if !tv && !vision { abilities.register(.orientation) { sim.orientation() } }
        abilities.register(.statusBar) { sim.statusBar() }
        abilities.register(.interface) { sim.interface() }
        abilities.register(.location) { sim.location() }
        abilities.register(.motion) { sim.motion() }
        abilities.register(.network) { sim.network() }
        if !vision { abilities.register(.inputSurface) { sim.inputSurface() } }
        abilities.register(.camera) { sim.camera() }
        abilities.register(.pasteboard) { sim.pasteboard() }
        abilities.register(.apps) { sim.apps() }
        abilities.register(.notify) { sim.notify() }
        abilities.register(.defaults) { sim.defaults() }
        abilities.register(.privacy) { sim.privacy() }
        abilities.register(.photos) { sim.photos() }
        if !tv && !vision {
            abilities.register(.shake) { sim.shake() }
            abilities.register(.watchPairing) { sim.watchPairing() }
        }
        return abilities
    }
}

/// The simulator family as a source of `Devices`.
final class SimulatorDevices: Devices {
    private let simulators: any Simulators

    init(_ simulators: any Simulators) {
        self.simulators = simulators
    }

    var all: [any Device] { simulators.all.map(SimulatorDevice.init) }

    func find(id: DeviceID) throws -> (any Device)? {
        simulators.find(udid: id.raw).map(SimulatorDevice.init)
    }
}

/// A role a simulator's abilities share, made the first time one asks.
private final class Once<Value>: @unchecked Sendable {
    private let make: @Sendable () -> Value
    private let lock = NSLock()
    private var made: Value?

    init(_ make: @escaping @Sendable () -> Value) {
        self.make = make
    }

    var value: Value {
        lock.lock()
        defer { lock.unlock() }
        if let made { return made }
        let value = make()
        made = value
        return value
    }
}

private struct SimulatorPower: Power {
    let simulator: any Simulator
    func turnOn() throws { try simulator.boot() }
    func turnOff() throws { try simulator.shutdown() }
}

extension DeviceKind.Platform {
    /// The platform a runtime's display name starts with — "watchOS 12.0".
    /// A runtime the host didn't name reads as iOS, the default device set's.
    init(runtime: String) {
        let word = runtime.split(separator: " ").first.map(String.init) ?? ""
        switch word {
        case "watchOS":           self = .watchOS
        case "tvOS":              self = .tvOS
        case "visionOS", "xrOS":  self = .visionOS
        default:                  self = .iOS
        }
    }
}
