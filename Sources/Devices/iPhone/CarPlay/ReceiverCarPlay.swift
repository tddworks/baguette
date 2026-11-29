import BaguetteDevice
import Foundation

/// A physical phone's existing CarPlay ability, with Baguette as its car.
/// Creation is deferred to attach, so listing phones never opens a cable or key.
final class ReceiverCarPlay: CarPlay, @unchecked Sendable {
    private let make: @Sendable () throws -> any ReceivingCar
    private let lock = NSRecursiveLock()
    private var receiving: (any ReceivingCar)?
    init(make: @escaping @Sendable () throws -> any ReceivingCar) { self.make = make }
    var isAttached: Bool { car?.hasPicture == true }
    var display: any Display { ReceiverDisplay(car: { [self] in car }) }
    private var car: (any ReceivingCar)? { lock.withLock { receiving } }
    func attach() throws {
        try lock.withLock {
            if receiving?.hasPicture == true { return }
            let car = try receiving ?? make()
            try car.attach()
            receiving = car
        }
    }
    func reattach() throws {
        try lock.withLock {
            receiving?.stop()
            receiving = nil
            try attach()
        }
    }
}

enum NativeCarPlayError: Error, LocalizedError {
    case noPicture, identityDirectoryMissing
    var errorDescription: String? {
        switch self {
        case .noPicture: "Baguette has no active CarPlay picture; unlock the selected iPhone and allow CarPlay"
        case .identityDirectoryMissing: "Native CarPlay requires BAGUETTE_CARPLAY_IDENTITY_DIR containing identity.pk8 and certificate.p7b"
        }
    }
}
