import BaguetteDevice
import Foundation

/// What a Vision Pro is driven with: its Home, Device Hub's camera and its
/// wearer's hands, over the simulator's one Indigo connection.
///
/// visionOS has no touchscreen: its UI answers gaze and pinch, which Device
/// Hub sends as its own pose message, not as a finger on iOS's `0x32`
/// digitizer slot — a tap there is delivered and ignored. An iPhone's Home
/// (pointer and mouse services created, then a button message on `0x33`)
/// takes visionOS's backboardd down. So nothing that reaches an iPhone's
/// input surface is registered; only what Device Hub's visionOS plugin
/// sends is. See `docs/features/vision-pro/design.md`.
public struct VisionProInput: Sendable {
    /// Device Hub's visionOS plugin presses Home as
    /// `IndigoHIDMessageForButton(0, 1|2, 0xC8)` — 200, the guest's Digital
    /// Crown (`DigitalDialService`).
    static let target: UInt32 = 0xC8
    static let home: UInt32 = 0

    public let buttons: ButtonLayout
    /// Device Hub's camera: where the wearer stands and looks.
    public let viewpoint: any Viewpoint
    /// Device Hub's Interact: the wearer's gaze and pinching hands, played
    /// as touch.
    public let hands: any Touch

    init(over connection: IndigoConnection, viewpoint: (any Viewpoint)? = nil, hands: (any Touch)? = nil) {
        buttons = ButtonLayout([
            HeadsetButton(name: "home", code: Self.home, connection: connection),
        ])
        let viewpoint = viewpoint ?? HeadsetViewpoint(over: connection)
        self.viewpoint = viewpoint
        self.hands = hands ?? HeadsetHands(over: connection, pose: { [viewpoint] in
            (viewpoint as? HeadsetViewpoint)?.pose ?? .identity
        })
    }
}

/// A button the headset presses with the simulator's own button message.
struct HeadsetButton: Button {
    let name: String
    let code: UInt32
    let connection: IndigoConnection
    var placement: Placement { .toolbar }

    func press(holding hold: Hold) -> Bool {
        connection.pressButton(code, named: name, holding: hold, on: VisionProInput.target)
    }
}
