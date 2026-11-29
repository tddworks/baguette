import AppKit
import CoreGraphics
import Foundation

/// `CarPlaySimulator` on this Mac: the window server's list, and Launch
/// Services to open Apple's app. Window titles need Screen Recording
/// permission; without it every title is empty and no car is found.
struct HostCarPlaySimulator: CarPlaySimulator {
    static let bundleID = "com.apple.CarPlaySimulator"

    func windows() -> [HostWindow] {
        let listed = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        return listed.compactMap { info in
            guard let number = info[kCGWindowNumber as String] as? UInt32,
                let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds)
            else { return nil }
            return HostWindow(
                number: number,
                owner: info[kCGWindowOwnerName as String] as? String ?? "",
                title: info[kCGWindowName as String] as? String ?? "",
                frame: frame)
        }
    }

    var isRunning: Bool { !running.isEmpty }

    func quit() throws {
        running.forEach { $0.terminate() }
    }

    private var running: [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID)
    }

    func session(of car: CarPlaySimulatorCar) -> CarPlaySession? {
        CarPlaySimulatorControls.connection(of: car)?.session
    }

    func connect(_ car: CarPlaySimulatorCar) throws {
        guard let button = CarPlaySimulatorControls.connection(of: car)?.button,
            CarPlaySimulatorControls.press(button)
        else { throw CarPlaySimulatorError.noConnectButton }
    }

    func open() throws {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) else {
            throw CarPlaySimulatorError.notInstalled
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        let opened = DispatchSemaphore(value: 0)
        let failure = OpenFailure()
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { _, error in
            failure.error = error
            opened.signal()
        }
        opened.wait()
        if let error = failure.error { throw error }
    }
}

enum CarPlaySimulatorError: Error, Equatable, LocalizedError {
    case notInstalled
    case noConnectButton

    var errorDescription: String? {
        switch self {
        case .notInstalled:
            "CarPlay Simulator isn't installed — it comes with Additional Tools for Xcode (developer.apple.com/download/all)"
        case .noConnectButton:
            "couldn't press CarPlay Simulator's connect button — grant Accessibility to the terminal running baguette"
        }
    }
}

/// Written before the semaphore is signalled, read after it is waited on.
private final class OpenFailure: @unchecked Sendable {
    var error: Error?
}
