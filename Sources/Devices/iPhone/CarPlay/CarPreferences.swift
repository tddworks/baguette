import BaguetteDevice
import Foundation
import Mockable

struct CarPlayPreference: Codable, Equatable, Sendable {
    var receiver: CarPlayReceiver
    var identityDirectory: String?
    /// The screen chosen for the phone's car; nil is the standard one.
    var screen: CarScreen? = nil
}
@Mockable
protocol CarPreferences: Sendable {
    func read(phone: String) -> CarPlayPreference?
    func save(_ preference: CarPlayPreference, phone: String)
}
