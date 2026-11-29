import BaguetteDevice
import Foundation

enum PhoneCarPlayError: Error, Equatable, LocalizedError {
    case noCar(phone: String)
    case notConnected(phone: String)
    case notDisconnected(phone: String)

    var errorDescription: String? {
        switch self {
        case .noCar(let phone):
            return "CarPlay Simulator didn't show a car for \(phone) — is the phone on the cable and unlocked?"
        case .notConnected(let phone):
            return "\(phone) didn't start CarPlay — unlock it, make sure no other car holds its CarPlay, and try again"
        case .notDisconnected(let phone):
            return "\(phone)'s previous CarPlay session didn't disconnect — close that car's connection and try again"
        }
    }
}

/// A phone's CarPlay. Its car is Apple's CarPlay Simulator, which finds the
/// phone on the cable as it launches: attaching (re)launches it when it shows
/// no car for the phone, waits for the window titled for this phone, and
/// connects the car's CarPlay session with the car's own connect button. It
/// never taps inside CarPlay. See docs/features/carplay/design.md.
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

    /// A car for the phone, with its CarPlay session connected.
    var isAttached: Bool {
        guard let car else { return false }
        return simulator.session(of: car) == .connected
    }

    func attach() throws {
        guard simulator.canCapture else { throw CarPlaySimulatorError.screenRecordingRequired }
        if isAttached { return }
        try startSession(on: car ?? launch())
    }

    /// Disconnects this phone through the car's own connection button.
    func disconnect() throws {
        guard let car, simulator.session(of: car) != .disconnected else { return }
        try simulator.connect(car)
        for _ in 0..<30 {
            guard let current = self.car else { return }
            if simulator.session(of: current) == .disconnected { return }
            pause(0.5)
        }
        throw PhoneCarPlayError.notDisconnected(phone: phone)
    }

    func reattach() throws {
        guard simulator.canCapture else { throw CarPlaySimulatorError.screenRecordingRequired }
        try disconnect()
        try attach()
    }

    private var car: CarPlaySimulatorCar? {
        CarPlaySimulatorCar.pick(among: simulator.windows(), phone: phone)
    }

    /// CarPlay Simulator finds the phone only as it launches, so one running
    /// without the phone's car is relaunched. It shows the phone's window
    /// within a few seconds; 20 s covers a phone slow to answer.
    private func launch() throws -> CarPlaySimulatorCar {
        if simulator.isRunning {
            try simulator.quit()
            for _ in 0..<20 where simulator.isRunning { pause(0.25) }
        }
        try simulator.open()
        for _ in 0..<40 {
            if let car { return car }
            pause(0.5)
        }
        throw PhoneCarPlayError.noCar(phone: phone)
    }

    /// Presses the car's connect button while the session is disconnected,
    /// then waits for it. An unlocked phone connects within ~3 s; a locked
    /// one gives up after ~10 s, so 15 s tells them apart.
    private func startSession(on car: CarPlaySimulatorCar) throws {
        if simulator.session(of: car) == .disconnected { try simulator.connect(car) }
        for _ in 0..<30 {
            if let current = self.car, simulator.session(of: current) == .connected { return }
            pause(0.5)
        }
        throw PhoneCarPlayError.notConnected(phone: phone)
    }
}
