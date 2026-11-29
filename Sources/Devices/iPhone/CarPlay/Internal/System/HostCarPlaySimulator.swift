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

    var errorDescription: String? {
        "CarPlay Simulator isn't installed — it comes with Additional Tools for Xcode (developer.apple.com/download/all)"
    }
}

/// Written before the semaphore is signalled, read after it is waited on.
private final class OpenFailure: @unchecked Sendable {
    var error: Error?
}
