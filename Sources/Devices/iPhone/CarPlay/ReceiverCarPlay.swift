import BaguetteDevice
import Foundation

/// A physical phone's existing CarPlay ability, with Baguette as its car.
/// Creation is deferred to attach, so listing phones never opens a cable or key.
final class ReceiverCarPlay: CarPlay, @unchecked Sendable {
    private let make: @Sendable (CarScreen) throws -> any ReceivingCar
    private let lock = NSRecursiveLock()
    private var receiving: (any ReceivingCar)?
    /// The screen chosen for the car: the one it is made with.
    private var chosen = CarScreen.standard
    /// Every viewer's one screen of whichever car is current, so a viewer
    /// watching when the car is replaced goes on to the new one.
    private lazy var shared = SharedScreen { [weak self] in self?.car?.screen() ?? MissingCarScreen() }
    init(make: @escaping @Sendable (CarScreen) throws -> any ReceivingCar) { self.make = make }
    var isAttached: Bool { car?.hasPicture == true }
    var display: any Display {
        let shared = lock.withLock { self.shared }
        return ReceiverDisplay(car: { [self] in car }, view: { shared.view() })
    }
    private var car: (any ReceivingCar)? { lock.withLock { receiving } }
    func attach() throws {
        try lock.withLock {
            if receiving?.hasPicture == true { return }
            let car = try receiving ?? make(chosen)
            try car.attach()
            receiving = car
        }
    }
    var screen: CarScreen { lock.withLock { chosen } }
    func choose(screen: CarScreen) throws {
        guard takes(screen) else { throw CarScreenError.fixed(screen) }
        try lock.withLock {
            guard screen != chosen else { return }
            chosen = screen
            // A car already attached reattaches once at the new screen, and
            // whoever was watching goes on to it; one not attached waits.
            guard let attached = receiving else { return }
            attached.stop()
            receiving = nil
            try attach()
            try shared.restart()
        }
    }
    func disconnect() {
        lock.withLock { receiving?.stop(); receiving = nil }
    }
    func takes(_ screen: CarScreen) -> Bool { screen.isDescribable }
    func reattach() throws {
        try lock.withLock {
            receiving?.stop()
            receiving = nil
            try attach()
            try shared.restart()
        }
    }
}

enum NativeCarPlayError: Error, LocalizedError {
    case noPicture, identityDirectoryMissing
    var errorDescription: String? {
        switch self {
        case .noPicture: "Baguette has no active CarPlay picture; unlock the selected iPhone and allow CarPlay"
        case .identityDirectoryMissing: "This build has no bundled CarPlay identity — choose a custom folder containing identity.pk8 and certificate.p7b, or set BAGUETTE_CARPLAY_IDENTITY_DIR"
        }
    }
}
