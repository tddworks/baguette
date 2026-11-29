import BaguetteDevice
import Foundation

/// A simulator's CarPlay, as the rest of the family reaches it: the
/// `ExternalDisplays` role, attached without Simulator.app where
/// CoreSimulator can start a session and through its menu where it can't.
/// What's inside — the order, the car, the guest patch — stays in this
/// folder. See docs/features/carplay/design.md.
enum SimulatorCarPlay {
    static func externalDisplays(
        of simulator: any Simulator, host: any DeviceHost, deviceSetPath: String?
    ) -> any ExternalDisplays {
        let udid = simulator.udid
        let menu = SimulatorMenuExternalDisplayPanel(enumerate: {
            try SimctlCapture.enumerate(udid: udid, deviceSetPath: deviceSetPath)
        })
        return HostExternalDisplays(panel: CarPlayAttachment(
            connection: SimulatorCarConnection(simulator: simulator, host: host, deviceSetPath: deviceSetPath),
            fallback: menu))
    }
}
