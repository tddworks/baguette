import BaguetteDevice
import Foundation

/// A button on a simulator's body and the HID usage pressing it sends — as
/// Apple's DeviceKit `chrome.json` declares it beside the button's image
/// (consumer page 12, telephony page 11, Apple's vendor page 0xFF01 for a
/// watch's left side button). Every chrome bundle that draws a button
/// agrees on its usage, so the table is per platform, not per model.
struct ButtonUsage: Equatable, Sendable {
    let name: String
    let usage: HIDUsage

    /// An iPhone's or iPad's side buttons.
    static let iOS = [
        ButtonUsage(name: "power", usage: HIDUsage(page: 12, usage: 0x30)),
        ButtonUsage(name: "volume-up", usage: HIDUsage(page: 12, usage: 0xE9)),
        ButtonUsage(name: "volume-down", usage: HIDUsage(page: 12, usage: 0xEA)),
        ButtonUsage(name: "action", usage: HIDUsage(page: 11, usage: 45)),
    ]

    /// A watch's crown and side buttons, from watch4's chrome.
    static let watchOS = [
        ButtonUsage(name: "digital-crown", usage: HIDUsage(page: 12, usage: 64)),
        ButtonUsage(name: "side-button", usage: HIDUsage(page: 12, usage: 149)),
        ButtonUsage(name: "left-side-button", usage: HIDUsage(page: 0xFF01, usage: 512)),
    ]

    /// iPhone Duo's side buttons as Device Hub presses them, measured on the
    /// device: its camera control is Apple's vendor keyboard `0x66`, not the
    /// telephony action usage.
    static let deviceHub = [
        ButtonUsage(name: "power", usage: HIDUsage(page: 12, usage: 0x30)),
        ButtonUsage(name: "volume-up", usage: HIDUsage(page: 12, usage: 0xE9)),
        ButtonUsage(name: "volume-down", usage: HIDUsage(page: 12, usage: 0xEA)),
        ButtonUsage(name: "action", usage: HIDUsage(page: 0xFF00, usage: 0x66)),
    ]

    /// The body buttons of a simulator on `platform`.
    static func onBody(of platform: DeviceKind.Platform) -> [ButtonUsage] {
        platform == .watchOS ? watchOS : iOS
    }
}
