import BaguetteDevice
import Foundation

/// One phone's selected car. Fresh device handles share this selection and
/// its live car; switching cannot leave the previous receiver connected.
final class PhoneCars: CarPlay, @unchecked Sendable {
    private let phone: String
    private let preferences: any CarPreferences
    private let make: @Sendable (CarPlayPreference) -> any CarPlay
    private let lock = NSRecursiveLock()
    private var preference: CarPlayPreference
    private var current: (any CarPlay)?
    init(phone: String, initial: CarPlayPreference, preferences: any CarPreferences,
         make: @escaping @Sendable (CarPlayPreference) -> any CarPlay) {
        self.phone = phone; self.preferences = preferences; self.make = make
        preference = preferences.read(phone: phone) ?? initial
    }
    var receivers: [CarPlayReceiver] { [.native, .simulator] }
    var receiver: CarPlayReceiver? { lock.withLock { preference.receiver } }
    var identityDirectory: String? { lock.withLock { preference.identityDirectory } }
    private var car: any CarPlay {
        lock.withLock {
            if let current { return current }
            let car = make(preference)
            // A new car has the screen chosen for the phone, where it can take it.
            if let screen = preference.screen { try? car.choose(screen: screen) }
            current = car; return car
        }
    }
    var isAttached: Bool { lock.withLock { current?.isAttached ?? false } }
    var display: any Display { car.display }
    func attach() throws { try lock.withLock { try car.attach() } }
    var screen: CarScreen { lock.withLock { current?.screen ?? preference.screen ?? .standard } }
    func choose(screen: CarScreen) throws {
        try lock.withLock {
            try car.choose(screen: screen)
            preference.screen = screen == .standard ? nil : screen
            preferences.save(preference, phone: phone)
        }
    }
    func takes(_ screen: CarScreen) -> Bool { car.takes(screen) }
    func reattach() throws { try lock.withLock { try car.reattach() } }
    func disconnect() throws { try lock.withLock { try current?.disconnect(); current = nil } }
    func choose(_ receiver: CarPlayReceiver, identityDirectory: String?) throws {
        try lock.withLock {
            let trimmed = (identityDirectory ?? preference.identityDirectory)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let directory = trimmed.flatMap { $0.isEmpty ? nil : $0 }
            let next = CarPlayPreference(receiver: receiver, identityDirectory: directory, screen: preference.screen)
            if next == preference { return }
            try current?.disconnect()
            current = nil; preference = next
            preferences.save(next, phone: phone)
        }
    }
}
