import BaguetteDevice
import Foundation

/// A keyboard paired to an Apple TV: its keys on the external keyboard
/// service. tvOS moves focus on the arrow keys, selects on Return and goes
/// back on Escape, as with a Bluetooth keyboard.
final class ExternalKeyboard: Key, @unchecked Sendable {
    /// `ExternalKeyboardService`, keyboard page 7.
    static let target: UInt32 = 100

    private let connection: IndigoConnection

    init(over connection: IndigoConnection) {
        self.connection = connection
    }

    func key(_ key: KeyboardKey, modifiers: Set<KeyModifier>, duration: Double) -> Bool {
        connection.key(key, modifiers: modifiers, holding: Hold(seconds: duration), on: Self.target)
    }
}
