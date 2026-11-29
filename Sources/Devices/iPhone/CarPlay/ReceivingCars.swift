import Foundation

/// The physical phones' native cars. Device lookups are fresh handles, but
/// the car survives them so one viewer cannot take CarPlay from another.
final class ReceivingCars: @unchecked Sendable {
    typealias Make = @Sendable (String, URL?) throws -> any ReceivingCar
    private let make: Make
    private let lock = NSLock()
    private var cars: [String: ReceiverCarPlay] = [:]
    init(make: @escaping Make = { phone, directory in
        guard let directory else { throw NativeCarPlayError.identityDirectoryMissing }
        return try NativeCarReceiver(phone: phone, identity: HostAccessoryIdentity.read(directory: directory))
    }) { self.make = make }

    func car(phone: String, directory: URL?) -> ReceiverCarPlay {
        lock.withLock {
            let key = phone + "\0" + (directory?.standardizedFileURL.path ?? "")
            if let car = cars[key] { return car }
            let make = self.make
            let car = ReceiverCarPlay(make: { try make(phone, directory) })
            cars[key] = car
            return car
        }
    }
}
