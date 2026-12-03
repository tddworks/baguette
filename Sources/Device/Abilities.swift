import Foundation

/// Something a device can be told to do, named by the role that does it.
/// The `Role` type travels with the key, so `require(.location)` hands
/// back an `any Location` the compiler checked.
public struct Ability<Role>: Sendable {
    public let name: String
    /// Whether the role acts on a running device. `Devices.require`
    /// refuses such an ability while the device isn't ready.
    public let needsReady: Bool

    public init(name: String, needsReady: Bool = false) {
        self.name = name
        self.needsReady = needsReady
    }
}

/// What one device can do: each registered ability mapped to the role
/// that plays it. Anything else is refused by name — never a fallback,
/// never a role that pretends.
///
/// A device family builds its abilities once, where the device is built;
/// that is the only place deciding what the family can do.
public struct Abilities: Sendable {
    private let device: String
    private var entries: [(name: String, role: Role)] = []

    /// How an entry's role is had: made by its own factory, or played by the
    /// role another ability names.
    private enum Role {
        case made(@Sendable () -> Any)
        case playedBy(String)
    }

    /// - Parameter device: the device's name, so a refusal can say whose it is.
    public init(device: String) {
        self.device = device
    }

    /// Register the role that plays `ability`. `make` runs on every
    /// `require`, so a role that is a fresh handle per call stays one.
    /// Registering an ability again replaces it in place.
    public mutating func register<Role>(_ ability: Ability<Role>, _ make: @escaping @Sendable () -> Role) {
        put(ability.name, .made { make() as Any })
    }

    /// Register `ability` as played by the role `source` names — a touch that
    /// is also a hand — so both are one object, whichever is asked first.
    /// Asking for it is refused by name when that role doesn't play it.
    public mutating func register<Role, Source>(_ ability: Ability<Role>, playedBy source: Ability<Source>) {
        put(ability.name, .playedBy(source.name))
    }

    private mutating func put(_ name: String, _ role: Role) {
        if let index = entries.firstIndex(where: { $0.name == name }) {
            entries[index] = (name, role)
        } else {
            entries.append((name, role))
        }
    }

    /// The role registered for `ability`, or a refusal naming the ability
    /// and the device.
    public func require<R>(_ ability: Ability<R>) throws -> R {
        guard let role = make(ability.name) as? R
        else { throw DeviceError.unable(ability: ability.name, device: device) }
        return role
    }

    private func make(_ name: String) -> Any? {
        switch entries.first(where: { $0.name == name })?.role {
        case .made(let make): make()
        case .playedBy(let source): entries.first(where: { $0.name == source }).flatMap {
            if case .made(let make) = $0.role { make() } else { nil }
        }
        case nil: nil
        }
    }

    /// A refusal naming what this device can't do.
    public func refusal(_ what: String) -> DeviceError {
        .unable(ability: what, device: device)
    }

    /// The registered abilities, in the order they were registered.
    public var names: [String] { entries.map(\.name) }
}
