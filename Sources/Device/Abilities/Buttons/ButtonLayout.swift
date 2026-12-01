import Foundation

/// A device's buttons, in the order it lays them out — the ones the user
/// can press on it, and the only ones: a press naming any other is refused.
public struct ButtonLayout: Sendable {
    public let buttons: [any Button]

    public init(_ buttons: [any Button]) {
        self.buttons = buttons
    }

    /// No buttons: a device with this layout has no `buttons` ability.
    public static let none = ButtonLayout([])

    /// The button the device lays out under `name`, if it has one.
    public func button(named name: String) -> (any Button)? {
        buttons.first { $0.name == name }
    }
}

public extension Ability where Role == ButtonLayout {
    static var buttons: Self { .init(name: "buttons", needsReady: true) }
}
