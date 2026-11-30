import BaguetteDevice
import Foundation

/// A simulator's CarPlay. Its car is the TVOut screen, plugged in by
/// `TVOutCarAttachment` where CoreSimulator can start a session and through
/// Simulator.app's menu where it can't. What's inside — the order, the car,
/// the guest patch — stays in this folder. See docs/features/carplay/design.md.
final class SimulatorCarPlay: CarPlay, @unchecked Sendable {
    let display: any Display
    private let attachment: any CarAttachment
    private let lock = NSLock()
    private var attachedAfterSuccess = false

    init(attachment: any CarAttachment, display: any Display) {
        self.attachment = attachment
        self.display = display
    }

    /// The simulator's CarPlay, wired to CoreSimulator, the guest and the menu.
    static func of(
        _ simulator: any Simulator, host: any DeviceHost, deviceSetPath: String?, display: any Display
    ) -> SimulatorCarPlay {
        let udid = simulator.udid
        let menu = SimulatorMenuCarAttachment(enumerate: {
            try SimctlCapture.enumerate(udid: udid, deviceSetPath: deviceSetPath)
        })
        return SimulatorCarPlay(
            attachment: TVOutCarAttachment(
                connection: SimulatorCarConnection(simulator: simulator, host: host, deviceSetPath: deviceSetPath),
                fallback: menu),
            display: display)
    }

    var isAttached: Bool {
        if attachment.hasCar { return true }
        return lock.withLock { attachedAfterSuccess }
    }

    func attach() throws {
        if isAttached { return }
        try attachment.attach()
        lock.withLock { attachedAfterSuccess = true }
    }

    func settle() { attachment.settle() }

    /// Deliberately doesn't consult `isAttached` — see `CarPlay.reattach`.
    /// The remembered success is dropped first, so an attach that plugs in
    /// nothing can't leave `isAttached` claiming a car.
    func reattach() throws {
        lock.withLock { attachedAfterSuccess = false }
        try attachment.reattach()
        lock.withLock { attachedAfterSuccess = true }
    }
}
