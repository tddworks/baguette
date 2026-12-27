import BaguetteDevice
import Foundation

/// `Privacy` backed by `xcrun simctl privacy <udid> <action> <service> <app>`.
///
/// simctl's own `grant all` and `revoke all` exit 0 and change only
/// location (iOS 27.2), so those go service by service. Its `reset all`
/// does reset them all, but only for a named app: without one it exits 0
/// and changes nothing, so every change here names one.
final class SimctlPrivacy: Privacy, @unchecked Sendable {
    private let udid: String
    private let deviceSetPath: String?
    private let subprocess: any Subprocess
    private let xcrun = URL(fileURLWithPath: "/usr/bin/xcrun")

    init(udid: String, deviceSetPath: String? = nil, subprocess: any Subprocess = HostSubprocess()) {
        self.udid = udid
        self.deviceSetPath = deviceSetPath
        self.subprocess = subprocess
    }

    func grant(_ service: PrivacyService, to bundleID: String) async throws {
        for service in service.members { try await change("grant", service, bundleID) }
    }

    func revoke(_ service: PrivacyService, from bundleID: String) async throws {
        for service in service.members { try await change("revoke", service, bundleID) }
    }

    func reset(_ service: PrivacyService, for bundleID: String) async throws {
        try await change("reset", service, bundleID)
    }

    private func change(_ action: String, _ service: PrivacyService, _ bundleID: String) async throws {
        let arguments = ["simctl"] + (deviceSetPath.map { ["--set", $0] } ?? [])
            + ["privacy", udid, action, service.rawValue, bundleID]
        let output = Output()
        let status = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, Error>) in
            do {
                try subprocess.run(
                    executable: xcrun, arguments: arguments,
                    onBytes: { output.append($0) }, onExit: { continuation.resume(returning: $0) })
            } catch {
                continuation.resume(throwing: error)
            }
        }
        guard status == 0 else { throw PrivacyError.failed(service: service, status: status, output: output.text) }
    }

    /// What simctl said; its bytes may arrive on a background queue.
    private final class Output: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()
        func append(_ chunk: Data) { lock.withLock { data.append(chunk) } }
        var text: String { lock.withLock { String(decoding: data, as: UTF8.self) } }
    }
}
