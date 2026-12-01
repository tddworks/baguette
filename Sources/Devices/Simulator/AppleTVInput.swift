import BaguetteDevice
import Foundation

/// What an Apple TV is driven with: its Siri Remote and a keyboard paired
/// to it, both over the simulator's one Indigo connection. tvOS has no
/// touchscreen, so there is no touch and no wheel.
///
/// Both send only to services the tvOS guest's SimulatorHID registers
/// itself at boot (`-[SimHIDVirtualServiceManager initWithEventSystem:]`),
/// so nothing is created first. iOS's targets — the `0x32` digitizer slot,
/// `0x33` for button messages — aren't among them, and the guest answers
/// an event for an unknown target by throwing, which takes `backboardd`
/// down. See `docs/features/apple-tv/design.md`.
public struct AppleTVInput: Sendable {
    public let remote: SiriRemote
    public let keyboard: any Key

    init(over connection: IndigoConnection) {
        remote = SiriRemote(over: connection)
        keyboard = ExternalKeyboard(over: connection)
    }
}

/// An Apple TV's remote: a thing with buttons. Pressing one reaches the
/// Apple TV through its remote service.
public struct SiriRemote: Sendable {
    /// `AppleTVRemoteButtonsService`, consumer page 12. The guest also keys
    /// it under 24, 27 and 30; any one reaches the same service.
    static let target: UInt32 = 21

    /// The remote's buttons, in the order of the remote: TV (`home`), Back,
    /// the clickpad's centre and edges, Play/Pause — the consumer page's menu
    /// usages: TV is Menu (`0x40`), Back is Menu Escape (`0x46`), the
    /// clickpad is Menu Pick / Menu Up … Right, the D-pad tvOS's focus
    /// engine moves by. Each measured on tvOS 27.2.
    public let buttons: ButtonLayout

    init(over connection: IndigoConnection) {
        let usages: [(String, UInt32)] = [
            ("home", 0x40), ("back", 0x46), ("select", 0x41), ("up", 0x42), ("down", 0x43),
            ("left", 0x44), ("right", 0x45), ("play-pause", 0xCD),
        ]
        buttons = ButtonLayout(usages.map { name, usage in
            RemoteButton(name: name, usage: HIDUsage(page: 12, usage: usage), connection: connection)
        })
    }
}

