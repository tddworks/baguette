import BaguetteDevice
import Foundation

enum TVOutCarAttachmentError: Error, Equatable, LocalizedError {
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
/// exist, and the description goes once both have read it. Nothing is ever
/// killed or restarted — a CarPlay app killed while it waits on carkitd
/// shows the user a crash dialog. Where this CoreSimulator can't start a
/// session, the Simulator menu does it instead.
///
/// Attaching returns once the car is plugged in and its session started:
/// that is all a stream needs to bind. The dashboard's few seconds and the
/// withdrawal settle afterwards on one serial lane, under the live
/// picture, and the next attach waits its turn on the same lane, so it
/// never meets a description being withdrawn. What counts as attached is
/// `CarState`'s.
final class TVOutCarAttachment: CarAttachment, Sendable {
    private let connection: any CarConnection
    private let fallback: any CarAttachment
    private let pause: @Sendable (TimeInterval) -> Void
    private let lane: DispatchQueue
    private let later: @Sendable (@escaping @Sendable () -> Void) -> Void

    init(
        connection: any CarConnection,
        fallback: any CarAttachment,
        pause: @escaping @Sendable (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) },
        later: (@Sendable (@escaping @Sendable () -> Void) -> Void)? = nil
    ) {
        let lane = DispatchQueue(label: "baguette.carplay.attach")
        self.connection = connection
        self.fallback = fallback
        self.pause = pause
        self.lane = lane
        self.later = later ?? { work in lane.async(execute: work) }
    }

    var hasCar: Bool {
        guard connection.supportsSession else { return fallback.hasCar }
        guard let screens = try? connection.screens(), let car = TVOutCar.among(screens) else { return false }
        return CarState.observed(
            plugged: connection.isPowered(car), dashboardShowing: connection.isDashboardShowing
        ).isAttached
    }

    /// Waits for the lane: every attach handed to it has settled by the
    /// time this returns.
    func settle() {
        guard connection.supportsSession else { return fallback.settle() }
        lane.sync {}
    }

    /// Brings the car to its dashboard, doing only what is missing: a car
    /// left plugged in keeps its screen on, since its dashboard may be
    /// coming up, and only has its session started again.
    func attach() throws {
        guard connection.supportsSession else { return try fallback.attach() }
        try plugIn(replugging: false)
    }

    /// Attaching again, from scratch. It never ends the session: asking the
    /// guest's bridge to end one that isn't running poisons it — it then
    /// refuses every request, a start included, as "already inactive" —
    /// and starting one that is running is harmless.
    func reattach() throws {
        guard connection.supportsSession else { return try fallback.reattach() }
        try plugIn(replugging: true)
    }

    private func plugIn(replugging: Bool) throws {
        let car = try lane.sync { () throws -> TVOutCar in
            guard let car = TVOutCar.among(try connection.screens()) else {
                throw TVOutCarAttachmentError.noCarScreen
            }
            log("[carplay] attaching a \(Int(car.size.width))x\(Int(car.size.height)) car on screen \(car.screenId)")
            try connection.describe(car)
            try connection.buildDigitizer()
            // Before the session: starting it launches the CarPlay app, which
            // dies at once unpatched, with a crash dialog on the Mac each time.
            try connection.patchDashboard()
            // The description is read on the hotplug. Reattaching replugs a
            // screen that is on; attaching leaves it on.
            let plugged = connection.isPowered(car)
            if plugged && replugging {
                try connection.power(car, on: false)
                pause(0.5)
            }
            if !plugged || replugging {
                try connection.power(car, on: true)
            }
            // Needs only the patch armed, not the car display (measured: a
            // session started with no wait after the hotplug comes up).
            try connection.startSession()
            return car
        }
        later { [self] in settle(car) }
        log("[carplay] car plugged in; the dashboard follows on the stream")
    }

    /// What follows the session, off the caller's path.
    private func settle(_ car: TVOutCar) {
        // carkitd builds the session from the description seconds later;
        // once the dashboard shows, it goes: a carkitd started while it
        // exists (the next boot) loops at full CPU once a car is attached.
        // Bounded — a dashboard that never shows mustn't leave the
        // description behind.
        for _ in 0..<20 {
            if connection.isDashboardShowing() { break }
            pause(0.5)
        }
        do { try connection.withdrawDescription(car) } catch { log("[carplay] description stayed: \(error)") }
        // The dashboard's first frame takes a moment; until then it's black.
        // Only a caller that settles waits for it.
        pause(3)
        log("[carplay] car attached")
    }
}
