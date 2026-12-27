import Foundation

/// One surface that plays every input role — touches, keys, the wheel, and
/// the device's buttons pressed over it. A simulator's display plane is one
/// (its Indigo surface); other devices register only the roles they have,
/// each on its own.
public protocol HID: Touch, Key, Scroll {
    /// The buttons this surface's device lays out, each pressed over it;
    /// `.none` when it has none.
    var buttons: ButtonLayout { get }
    /// Whether its wheel scrolls anything. A screen without one is refused a
    /// scroll by name, never told it worked.
    var hasWheel: Bool { get }
}

public extension HID {
    var hasWheel: Bool { true }
}

public extension Abilities {
    /// One screen's input, every role played by the same surface.
    static func input(of device: String, all hid: any HID) -> Abilities {
        let buttons = hid.buttons
        return .input(
            of: device, touch: hid, buttons: buttons.buttons.isEmpty ? nil : buttons, key: hid,
            scroll: hid.hasWheel ? hid : nil)
    }
}
