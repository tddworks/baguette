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
    /// A car was stopped to be replaced (another screen, a reattach) and its
    /// successor is not attached yet: choosing that screen again retries it.
    private var replacing = false

    /// Attaches a car unless one is. Whenever a new car is made, everyone
    /// already watching moves to it — after the receiver's lock is let go,
    /// since a viewer starting holds the shared screen's lock and asks for
    /// the car (one lock order: never the shared screen's under this one).
    func attach() throws {
        let viewers: SharedScreen? = try lock.withLock {
            if receiving?.hasPicture == true { return nil }
            let fresh = receiving == nil
            let car = try receiving ?? make(chosen)
            try car.attach()
            receiving = car
            replacing = false
            return fresh ? shared : nil
        }
        try viewers?.restart()
    }
    var screen: CarScreen { lock.withLock { chosen } }
    func choose(screen: CarScreen) throws {
        guard takes(screen) else { throw CarScreenError.fixed(screen) }
        let replace: Bool = lock.withLock {
            // The same screen is a no-op — unless switching to it failed
            // part-way, when it is tried again.
            guard screen != chosen || replacing else { return false }
            chosen = screen
            // A car already attached is replaced at the new screen; one not
            // attached takes it when it is.
            guard let attached = receiving else { return replacing }
            attached.stop()
            receiving = nil
            replacing = true
            return true
        }
        if replace { try attach() }
    }
    func disconnect() {
        lock.withLock { receiving?.stop(); receiving = nil }
    }
    func takes(_ screen: CarScreen) -> Bool { screen.isDescribable }
    func reattach() throws {
        lock.withLock {
            receiving?.stop()
            receiving = nil
            replacing = true
        }
        try attach()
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
