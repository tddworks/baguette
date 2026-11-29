import Foundation

/// Native receiving is explicit while Apple's window-backed car remains the
/// default. Native uses its bundled identity unless a directory overrides it;
/// a missing identity never falls back to a window.
enum CarPlayRoute: Equatable, Sendable {
    case simulator
    case native(directory: URL?)
    init(environment: [String: String]) {
        guard environment["BAGUETTE_CARPLAY_RECEIVER"] == "native" else { self = .simulator; return }
        let path = environment["BAGUETTE_CARPLAY_IDENTITY_DIR"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        self = .native(directory: path.flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) })
    }
}
