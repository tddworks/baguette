/// Something of the user's an app has to be allowed to reach, by the name
/// `simctl privacy` gives it. `camera` works though simctl's help leaves it
/// out (docs/features/privacy/README.md).
public enum PrivacyService: String, CaseIterable, Sendable {
    case all
    case calendar
    case camera
    case contacts
    case contactsLimited = "contacts-limited"
    case location
    case locationAlways = "location-always"
    case mediaLibrary = "media-library"
    case microphone
    case motion
    case photos
    case photosAdd = "photos-add"
    case reminders
    case siri

    /// Permissions someone may ask for that can't be set.
    public static let unsupported = ["notifications"]

    public init(named name: String) throws {
        if Self.unsupported.contains(name) { throw PrivacyError.unsupported(service: name) }
        guard let service = Self(rawValue: name) else { throw PrivacyError.unknown(service: name) }
        self = service
    }

    /// The services a grant or a revoke changes: this one, or for `all` each
    /// there is. Of two levels of one permission, `all` takes the fuller.
    public var members: [PrivacyService] {
        guard self == .all else { return [self] }
        return Self.allCases.filter { ![.all, .contactsLimited, .location].contains($0) }
    }
}
