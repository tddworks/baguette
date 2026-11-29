import BaguetteDevice
import Foundation
import Mockable

struct CarPlayPreference: Codable, Equatable, Sendable {
    var receiver: CarPlayReceiver
    var identityDirectory: String?
}
@Mockable
protocol CarPreferences: Sendable {
    func read(phone: String) -> CarPlayPreference?
    func save(_ preference: CarPlayPreference, phone: String)
}
