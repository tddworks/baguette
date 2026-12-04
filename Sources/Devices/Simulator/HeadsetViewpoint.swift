import BaguetteDevice
import Foundation

/// A Vision Pro's viewpoint, sent as Device Hub sends its camera: a whole
/// head pose on the headset's pose service, never a change.
///
/// The headset can't be asked where the head is, so this remembers the last
/// pose the simulator confirmed, starting from the default view, and moves
/// on from there — one read-move-place under one lock, so two moves never
/// start from the same pose. One per device for as long as baguette runs
/// (`forDevice`), so a pose outlives the request that placed it. A move made
/// in Device Hub meanwhile isn't seen: the next move here starts from this
/// one's last pose.
final class HeadsetViewpoint: Viewpoint, @unchecked Sendable {
    private let connection: IndigoConnection
    private let lock = NSLock()
    private var current = HeadPose.identity

    init(over connection: IndigoConnection) {
        self.connection = connection
    }

    /// Where the head is now: the last pose the simulator confirmed.
    var pose: HeadPose { lock.withLock { current } }

    func move(_ move: ViewpointMove) -> Bool {
        lock.withLock { placeLocked(move.applied(to: current)) }
    }

    func place(_ pose: HeadPose) -> Bool {
        lock.withLock { placeLocked(pose) }
    }

    private func placeLocked(_ pose: HeadPose) -> Bool {
        guard connection.place(PalomaPose(pose)) else { return false }
        current = pose
        return true
    }

    // MARK: - one per device

    nonisolated(unsafe) private static var registry: [String: HeadsetViewpoint] = [:]
    private static let registryLock = NSLock()

    /// The viewpoint of the device `key` names, made over `connection` the
    /// first time.
    static func forDevice(_ key: String, over connection: @autoclosure () -> IndigoConnection) -> HeadsetViewpoint {
        registryLock.withLock {
            if let known = registry[key] { return known }
            let made = HeadsetViewpoint(over: connection())
            registry[key] = made
            return made
        }
    }
}
