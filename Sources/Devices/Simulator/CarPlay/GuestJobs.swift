import Foundation

/// The guest's launchd jobs, as `launchctl list` prints them:
/// `<pid or -> <last exit> <label>` per line.
struct GuestJobs: Equatable, Sendable {
    let listing: String

    /// Whether the app with this bundle id is running — app jobs are
    /// labelled `UIKitApplication:<bundle id>[<instance>]…`.
    func isAppRunning(_ bundleID: String) -> Bool {
        running { $0.hasPrefix("UIKitApplication:\(bundleID)[") }
    }

    private func running(_ matches: (String) -> Bool) -> Bool {
        listing.split(separator: "\n").contains { line in
            let fields = line.split(whereSeparator: \.isWhitespace)
            return fields.count >= 3 && Int(fields[0]) != nil && matches(String(fields[2]))
        }
    }
}
