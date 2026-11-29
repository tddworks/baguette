import BaguetteDevice
import Foundation

/// `CarConnection` on a booted simulator: `simctl` for the screens and
/// the guest's launchd, CoreSimulator for the session, the Indigo channel
/// for the digitizer. Every step is one outside call; the order is
/// `CarPlayAttachment`'s.
final class SimulatorCarConnection: CarConnection, @unchecked Sendable {
    private let simulator: any Simulator
    private let host: any DeviceHost
    private let deviceSetPath: String?

    init(simulator: any Simulator, host: any DeviceHost, deviceSetPath: String?) {
        self.simulator = simulator
        self.host = host
        self.deviceSetPath = deviceSetPath
    }

    private var udid: String { simulator.udid }
    private var device: NSObject? { host.resolveDevice(udid: udid) }

    var supportsSession: Bool { device.map(CoreSimulatorCarPlay.supportsSession) ?? false }

    func screens() throws -> [ConnectedScreenRecord] {
        SimctlIOEnumerate.connectedScreens(
            from: try SimctlCapture.enumerate(udid: udid, deviceSetPath: deviceSetPath))
    }

    func describe(_ car: CarDisplay) throws {
        let file = try descriptionFile()
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try car.description().write(to: file, options: .atomic)
    }

    func isDashboardShowing() -> Bool {
        let set = deviceSetPath.map { ["--set", $0] } ?? []
        let listed = try? SimctlCapture.run(udid: udid, arguments: ["simctl"] + set + ["spawn", udid, "launchctl", "list"])
        return GuestJobs(listing: listed?.stdout ?? "").isAppRunning("com.apple.CarPlayWallpaper")
    }

    func withdrawDescription(_ car: CarDisplay) throws {
        let file = try descriptionFile()
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }

    func isPowered(_ car: CarDisplay) -> Bool {
        device.map { CoreSimulatorCarPlay.isPowered($0, screenID: car.screenId) } ?? false
    }

    func buildDigitizer() throws {
        let channel = SimulatorKitIndigoChannel()
        guard let device, channel.connect(to: device),
            channel.send(.createCarPlayService(hasTouchScreen: true)) == .delivered
        else { throw CarConnectionError.unavailable("could not build the CarPlay digitizer") }
    }

    func power(_ car: CarDisplay, on: Bool) throws {
        try simctl(["io", udid, "screenConfig", "--display=\(car.screenId)", "power", on ? "on" : "off"])
    }

    func startSession() throws {
        guard let device else { throw SimulatorError.notFound(udid: udid) }
        try CoreSimulatorCarPlay.setSession(device, active: true)
    }

    func patchDashboard() throws {
        guard let patch = InjectedDylibInstaller.installIfNeeded(.carPlaySupport) else {
            throw CarConnectionError.unavailable("CarPlaySupport.dylib is not installed")
        }
        let (simulator, armed, failure) = (self.simulator, DispatchSemaphore(value: 0), ArmFailure())
        Task.detached {
            do { try await SimctlSimulatorInjection().arm(dylibPath: patch, on: simulator) }
            catch { failure.error = error }
            armed.signal()
        }
        armed.wait()
        if let error = failure.error { throw error }
    }

    private func descriptionFile() throws -> URL {
        guard let device, let data = CoreSimulatorCarPlay.dataDirectory(device) else {
            throw SimulatorError.notFound(udid: udid)
        }
        return CarDisplay.descriptionFile(inDeviceData: data)
    }

    private func simctl(_ arguments: [String]) throws {
        let set = deviceSetPath.map { ["--set", $0] } ?? []
        _ = try SimctlCapture.run(udid: udid, arguments: ["simctl"] + set + arguments, timeout: 15)
    }
}

/// Carries the arm's error out of its task; written before the semaphore
/// is signalled, read after it is waited on.
private final class ArmFailure: @unchecked Sendable {
    var error: Error?
}
