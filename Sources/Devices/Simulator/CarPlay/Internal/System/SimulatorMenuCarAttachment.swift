import BaguetteDevice
import Foundation

/// AppleScript click of Simulator → I/O → External Displays → CarPlay —
/// the fallback for a CoreSimulator that can't start a CarPlay session
/// itself (see `TVOutCarAttachment`). Raises the phone window first so the
/// menu targets the right device. Xcode 27 ships no Simulator.app, so
/// there this fails with `Can't get application "Simulator"`.
final class SimulatorMenuCarAttachment: CarAttachment, @unchecked Sendable {
    private let osascript: URL
    private let enumerate: () throws -> String

    init(
        osascript: URL = URL(fileURLWithPath: "/usr/bin/osascript"),
        enumerate: @escaping () throws -> String
    ) {
        self.osascript = osascript
        self.enumerate = enumerate
    }

    /// Simulator.app's menu leaves a screen listed while its window lives.
    var hasCar: Bool {
        (try? enumerate()).map(SimctlIOEnumerate.isCarPlayConnected) ?? false
    }

    func attach() throws {
        try run(menu: """
            click menu item "CarPlay" of menu 1 of extItem
            delay 1.0
            """)
    }

    /// Disabled → CarPlay, for a persistent black TVOut surface.
    func reattach() throws {
        try run(menu: """
            click menu item "Disabled" of menu 1 of extItem
            delay 1.2
            click extItem
            delay 0.25
            click menu item "CarPlay" of menu 1 of extItem
            delay 1.5
            """)
    }

    /// Simulator.app's menu attaches the car whole; nothing follows.
    func settle() {}

    private func run(menu clicks: String) throws {
        let script = """
            tell application "Simulator" to activate
            delay 0.4
            tell application "System Events"
              tell process "Simulator"
                set frontmost to true
                repeat with w in every window
                  set n to name of w
                  if n contains "iPhone" and n does not contain "CarPlay" then
                    perform action "AXRaise" of w
                    exit repeat
                  end if
                end repeat
                delay 0.25
                set ioMenu to menu "I/O" of menu bar 1
                set extItem to menu item "External Displays" of ioMenu
                click extItem
                delay 0.25
                \(clicks)
              end tell
            end tell
            """
        let process = Process()
        let errors = Pipe()
        process.executableURL = osascript
        process.arguments = ["-e", script]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        process.environment = ProcessInfo.processInfo.environment
        try process.run()
        let said = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw ExternalDisplaysError.enableFailed(
                status: process.terminationStatus,
                message: said.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}

enum ExternalDisplaysError: Error, Equatable {
    case enableFailed(status: Int32, message: String)
}

extension ExternalDisplaysError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .enableFailed(let status, let message):
            return "Simulator.app's I/O menu failed (osascript exit \(status)): \(message)"
        }
    }
}
