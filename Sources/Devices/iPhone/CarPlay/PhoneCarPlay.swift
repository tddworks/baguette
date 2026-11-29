import BaguetteDevice
import Foundation

enum PhoneCarPlayError: Error, Equatable, LocalizedError {
    case noCar(phone: String)

    var errorDescription: String? {
        switch self {
        case .noCar(let phone):
            return "CarPlay Simulator didn't show a car for \(phone) — is the phone on the cable and unlocked?"
        }
    }
}

/// A phone's CarPlay. Its car is Apple's CarPlay Simulator, which connects
/// to the phone on the cable as it launches: attaching (re)launches it and
/// waits for the window titled for this phone. It never clicks into CarPlay — the car's
/// screen is shown as it is, its own home included. See
/// docs/features/carplay/design.md.
final class PhoneCarPlay: CarPlay, Sendable {
    let display: any Display
    private let phone: String
    private let simulator: any CarPlaySimulator
    private let pause: @Sendable (TimeInterval) -> Void

    init(
        phone: String, simulator: any CarPlaySimulator, display: any Display,
        pause: @escaping @Sendable (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) }
    ) {
        self.phone = phone
        self.simulator = simulator
        self.display = display
        self.pause = pause
    }

    var isAttached: Bool { car != nil }

    func attach() throws {
        if isAttached { return }
        try connect()
    }

    /// Relaunches CarPlay Simulator, whatever it shows now.
    func reattach() throws {
        try connect()
    }

    private var car: CarPlaySimulatorCar? {
        CarPlaySimulatorCar.pick(among: simulator.windows(), phone: phone)
    }

    /// CarPlay Simulator connects to the phone only as it launches, so one
    /// running without the phone's car is relaunched. It shows the phone's
    /// window within a few seconds; 20 s covers a phone slow to answer.
    private func connect() throws {
        if simulator.isRunning {
            try simulator.quit()
            for _ in 0..<20 where simulator.isRunning { pause(0.25) }
        }
        try simulator.open()
        for _ in 0..<40 {
            if car != nil { return }
            pause(0.5)
        }
        throw PhoneCarPlayError.noCar(phone: phone)
    }
}
