import BaguetteDevice
import Foundation

/// Production `Displays` — the phone plane and pinned panels share one
/// enumerate probe so screen ids stay consistent across resolves.
final class SimulatorKitDisplays: Displays, @unchecked Sendable {
    let phone: any Display
    private let udid: String
    private let deviceSetPath: String?
    private let host: any DeviceHost
    private let hinge: any Hinge
    private let keys: (any DeviceKeys)?
    private let body: [ButtonUsage]
    private let wheel: Bool
    private let rotates: Bool
    private let angleReader: (any Hinge)?
    private let enumerateIO: () throws -> String

    /// `keys` presses a foldable's hardware keys through the guest; a
    /// display with several panels routes buttons there. `angleReader` reads
    /// the hinge afresh when Core Device can't say which panel is lit.
    init(
        udid: String, host: any DeviceHost, hinge: any Hinge, keys: (any DeviceKeys)? = nil,
        body: [ButtonUsage] = ButtonUsage.iOS, wheel: Bool = true, rotates: Bool = true,
        angleReader: (any Hinge)? = nil, deviceSetPath: String? = nil
    ) {
        let enumerateIO = { try SimctlCapture.enumerate(udid: udid, deviceSetPath: deviceSetPath) }
        self.udid = udid
        self.deviceSetPath = deviceSetPath
        self.host = host
        self.hinge = hinge
        self.keys = keys
        self.body = body
        self.wheel = wheel
        self.rotates = rotates
        self.angleReader = angleReader
        self.enumerateIO = enumerateIO
        self.phone = SimulatorKitDisplay(
            kind: .phone,
            udid: udid,
            deviceSetPath: deviceSetPath,
            host: host,
            enumerateIO: enumerateIO,
            hinge: hinge,
            keys: keys,
            body: body,
            wheel: wheel,
            rotates: rotates,
            guestHinge: angleReader
        )
    }

    func panel(_ panel: IntegratedPanel) -> any Display {
        SimulatorKitDisplay(
            kind: .phone,
            udid: udid,
            deviceSetPath: deviceSetPath,
            host: host,
            enumerateIO: enumerateIO,
            hinge: hinge,
            keys: keys,
            body: body,
            wheel: wheel,
            pinnedPanel: panel,
            rotates: rotates,
            guestHinge: angleReader
        )
    }
}
