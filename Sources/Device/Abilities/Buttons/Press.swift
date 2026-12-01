import Foundation

/// The user pressing one of the device's buttons and holding it — an act
/// on its `ButtonLayout`. It names the button and the hold, and the button
/// presses itself. A button the device doesn't lay out is refused by name.
/// Longer holds drive iOS gestures like the action button's "Hold for
/// Ring" prompt or power's Siri/SOS path.
public struct Press: Gesture, Equatable {
    public static let wireType = "button"
    public static var ability: Ability<ButtonLayout> { .buttons }

    public let button: String
    public let hold: Hold

    public init(button: String, hold: Hold = .tap) {
        self.button = button
        self.hold = hold
    }

    public static func parse(_ dict: [String: Any]) throws -> Press {
        Press(
            button: try Field.requiredString(dict, "button"),
            hold: Hold(seconds: Field.optionalDouble(dict, "duration", default: 0)))
    }

    public func missing(from layout: ButtonLayout) -> String? {
        layout.button(named: button) == nil ? button : nil
    }

    public func execute(on layout: ButtonLayout) -> Bool {
        layout.button(named: button)?.press(holding: hold) ?? false
    }
}
