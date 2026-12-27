import Foundation
import Mockable

/// What the apps on a device may reach — photos, the camera, the user's
/// location — set without answering a prompt. It only changes access: no
/// tool reads it back, so nothing here claims to know it.
@Mockable
public protocol Privacy: Sendable {
    /// Let the app use the service without asking.
    func grant(_ service: PrivacyService, to bundleID: String) async throws
    /// Deny the app the service, as if the user had said no.
    func revoke(_ service: PrivacyService, from bundleID: String) async throws
    /// Forget the answer: the app asks again when it next needs the service.
    func reset(_ service: PrivacyService, for bundleID: String) async throws
}

public enum PrivacyError: Error, Equatable, CustomStringConvertible {
    /// A permission iOS has, that can't be set from outside.
    case unsupported(service: String)
    case unknown(service: String)
    case failed(service: PrivacyService, status: Int32, output: String)

    public var description: String {
        switch self {
        case .unsupported(let service):
            return "\(service) can't be set: simctl has no service for them, so answer the app's own prompt"
        case .unknown(let service):
            return "\(service) isn't a service; use one of "
                + PrivacyService.allCases.map(\.rawValue).joined(separator: ", ")
        case .failed(let service, let status, let output):
            let reason = Self.reason(in: output)
            return "\(service.rawValue): " + (reason.isEmpty ? "xcrun simctl privacy exited \(status)" : reason)
        }
    }

    /// What went wrong in simctl's words, without its error domains or the
    /// underlying error that repeats it.
    private static func reason(in output: String) -> String {
        output.split(separator: "\n")
            .prefix { !$0.hasPrefix("Underlying error") }
            .filter { !$0.hasPrefix("An error was encountered") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: " ")
    }
}
