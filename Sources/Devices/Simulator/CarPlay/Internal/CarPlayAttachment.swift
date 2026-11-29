import BaguetteDevice
import Foundation

enum CarPlayAttachmentError: Error, Equatable, LocalizedError {
    case noCarScreen

    var errorDescription: String? {
        switch self {
        case .noCarScreen: return "this simulator has no TVOut screen to attach a CarPlay car to"
        }
    }
}

/// Attaches CarPlay to a simulator without Simulator.app.
///
/// The order is the whole recipe: the guest reads the car's description
/// only when TVOut is plugged in, CarPlay's session needs the car display
/// to exist, and the dashboard builds its session from the display it
/// finds at launch — so it is relaunched last. Where this CoreSimulator
/// can't start a session, the Simulator menu does it instead.
final class CarPlayAttachment: ExternalDisplayPanel, Sendable {
    private let connection: any CarConnection
    private let fallback: any ExternalDisplayPanel
    private let pause: @Sendable (TimeInterval) -> Void

    init(
        connection: any CarConnection,
        fallback: any ExternalDisplayPanel,
        pause: @escaping @Sendable (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) }
    ) {
        self.connection = connection
        self.fallback = fallback
        self.pause = pause
    }

    var hasCarPlay: Bool {
        guard connection.supportsSession else { return fallback.hasCarPlay }
        guard let screens = try? connection.screens(), let car = CarDisplay.among(screens) else { return false }
        return connection.isDescribed(car) && connection.isPowered(car)
    }

    func enableCarPlay() throws {
        guard connection.supportsSession else { return try fallback.enableCarPlay() }
        try attach()
    }

    func recoverCarPlay() throws {
        guard connection.supportsSession else { return try fallback.recoverCarPlay() }
        try connection.session(active: false)
        try attach()
    }

    private func attach() throws {
        guard let car = CarDisplay.among(try connection.screens()) else {
            throw CarPlayAttachmentError.noCarScreen
        }
        log("[carplay] attaching a \(Int(car.size.width))x\(Int(car.size.height)) car on screen \(car.screenId)")
        try connection.describe(car)
        try connection.buildDigitizer()
        try connection.power(car, on: false)
        pause(0.5)
        try connection.power(car, on: true)
        pause(1)
        try connection.session(active: true)
        pause(1)
        try connection.relaunchDashboard()
        // Its first frame takes a moment; until then the car is black.
        pause(3)
        log("[carplay] dashboard relaunched")
    }
}
