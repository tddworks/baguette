/// The car's CarPlay session with the phone, as CarPlay Simulator's
/// connection button names it to Accessibility.
enum CarPlaySession: String, Equatable, Sendable {
    case disconnected = "Disconnected"
    case connecting = "Connecting"
    case connected = "Connected"

    /// The session a button's description names; nil for any other button.
    init?(buttonDescription: String) {
        self.init(rawValue: buttonDescription)
    }
}
