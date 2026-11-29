import Foundation

public enum CarPlayReceiver: String, Codable, Sendable, CaseIterable {
    case native, simulator
}
public enum CarPlayChoiceError: Error, LocalizedError {
    case unsupported, identityRequired
    public var errorDescription: String? {
        switch self {
        case .unsupported: "This device has no selectable CarPlay receiver"
        case .identityRequired: "Choose an identity folder containing identity.pk8 and certificate.p7b"
        }
    }
}
