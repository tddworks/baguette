import BaguetteDevice
import Foundation

/// The physical phones' native cars. Device lookups are fresh handles, but
/// the car survives them so one viewer cannot take CarPlay from another.
final class ReceivingCars: @unchecked Sendable {
    typealias Make = @Sendable (String, URL?, CarScreen) throws -> any ReceivingCar
    private let make: Make
    private let lock = NSLock()
    private var selections: [String: PhoneCars] = [:]
    private var cars: [String: ReceiverCarPlay] = [:]
    init(make: @escaping Make = { phone, directory, screen in
        return try NativeCarReceiver(phone: phone, identity: HostAccessoryIdentity.read(directory: directory), screen: screen)
    }) { self.make = make }

    func selection(phone: String, name: String, route: CarPlayRoute) -> PhoneCars {
        lock.withLock {
            if let selection = selections[phone] { return selection }
            let initial: CarPlayPreference
            switch route {
            case .native(let directory): initial = .init(receiver: .native, identityDirectory: directory?.path)
            case .simulator: initial = .init(receiver: .simulator, identityDirectory: ProcessInfo.processInfo.environment["BAGUETTE_CARPLAY_IDENTITY_DIR"])
            }
            let selection = PhoneCars(phone: phone, initial: initial, preferences: HostCarPreferences()) { [self] preference in
                if preference.receiver == .native {
                    return car(phone: phone, directory: preference.identityDirectory.map { URL(fileURLWithPath: $0) })
                }
                let simulator = HostCarPlaySimulator()
                return PhoneCarPlay(phone: name, simulator: simulator,
                    display: CarPlaySimulatorDisplay(phone: name, simulator: simulator, mouse: HostMouse(),
                                                     screen: { CarPlaySimulatorScreen(car: $0) }))
            }
            selections[phone] = selection
            return selection
        }
    }

    func car(phone: String, directory: URL?) -> ReceiverCarPlay {
        lock.withLock {
            let key = phone + "\0" + (directory?.standardizedFileURL.path ?? "")
            if let car = cars[key] { return car }
            let make = self.make
            let car = ReceiverCarPlay(make: { try make(phone, directory, $0) })
            cars[key] = car
            return car
        }
    }
}
