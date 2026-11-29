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
/// only when TVOut is plugged in, the CarPlay app must carry the patch
/// before a session launches it, the session needs the car display to
/// exist, and the description goes once both have read it. Nothing is ever killed or restarted — a CarPlay app killed while
/// it waits on carkitd shows the user a crash dialog. Where this
/// CoreSimulator can't start a session, the Simulator menu does it instead.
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
        return connection.isPowered(car)
    }

    func enableCarPlay() throws {
        guard connection.supportsSession else { return try fallback.enableCarPlay() }
        try attach()
    }

    /// Attaching again, from scratch. It never ends the session: asking the
    /// guest's bridge to end one that isn't running poisons it — it then
    /// refuses every request, a start included, as "already inactive" —
    /// and starting one that is running is harmless.
    func recoverCarPlay() throws {
        guard connection.supportsSession else { return try fallback.recoverCarPlay() }
        try attach()
    }

    private func attach() throws {
        guard let car = CarDisplay.among(try connection.screens()) else {
            throw CarPlayAttachmentError.noCarScreen
        }
        log("[carplay] attaching a \(Int(car.size.width))x\(Int(car.size.height)) car on screen \(car.screenId)")
        try connection.describe(car)
        try connection.buildDigitizer()
        // Before the session: starting it launches the CarPlay app, which
        // dies at once unpatched, with a crash dialog on the Mac each time.
        try connection.patchDashboard()
        try connection.power(car, on: false)
        pause(0.5)
        try connection.power(car, on: true)
        pause(1)
        try connection.startSession()
        // carkitd builds the session from the description seconds later;
        // once the dashboard shows, it goes: a carkitd started while it
        // exists (the next boot) loops at full CPU once a car is attached.
        // Bounded — a dashboard that never shows mustn't hang the attach,
        // nor leave the description behind.
        for _ in 0..<20 {
            if connection.isDashboardShowing() { break }
            pause(0.5)
        }
        try connection.withdrawDescription(car)
        // The dashboard's first frame takes a moment; until then it's black.
        pause(3)
        log("[carplay] car attached")
    }
}
