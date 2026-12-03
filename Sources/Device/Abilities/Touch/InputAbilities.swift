import Foundation

public extension Ability where Role == any Touch {
    static var touch: Self { .init(name: "touch", needsReady: true) }
}

public extension Ability where Role == any Key {
    static var key: Self { .init(name: "key", needsReady: true) }
}

public extension Ability where Role == any Scroll {
    static var scroll: Self { .init(name: "scroll", needsReady: true) }
}

public extension Device {
    /// Its own screen's input: its input abilities, each made once, so a
    /// finger lifts where it went down. An Apple TV has nothing to touch,
    /// only its remote's buttons and a keyboard. Refused, naming touch, when
    /// the device has nothing to touch, press or key, or isn't running.
    func input() throws -> Abilities {
        let screen = abilities.resolvingInputOnce()
        do {
            _ = try require(.touch, from: screen)
        } catch {
            guard (try? require(.buttons, from: screen)) != nil || (try? require(.key, from: screen)) != nil
            else { throw error }
        }
        return screen
    }
}

public extension Abilities {
    /// One screen's input: its touch — and its hand, when that touch is one —
    /// and the buttons, keys, wheel and typing its device has. A device with
    /// keys and no typing of its own types by keystrokes. One it lacks is absent — asking for it is refused by name,
    /// never answered by a role that pretends.
    static func input(
        of device: String, touch: any Touch,
        buttons: ButtonLayout? = nil, key: (any Key)? = nil, scroll: (any Scroll)? = nil,
        typing: (any Typing)? = nil
    ) -> Abilities {
        var abilities = Abilities(device: device)
        abilities.register(.touch) { touch }
        if let hand = touch as? any Hand { abilities.register(.hand) { hand } }
        if let buttons { abilities.register(.buttons) { buttons } }
        if let key { abilities.register(.key) { key } }
        if let scroll { abilities.register(.scroll) { scroll } }
        if let typing = typing ?? key.map(KeystrokeTyping.init(key:)) { abilities.register(.typing) { typing } }
        return abilities
    }

    /// These abilities with their input made once and kept: a gesture session
    /// asks for a role per gesture, and a finger that went down on one
    /// touch has to move and lift on that same one — and so do several
    /// fingers, on a hand played by that touch.
    func resolvingInputOnce() -> Abilities {
        var abilities = self
        abilities.keep(.touch)
        abilities.keep(.hand)
        abilities.keep(.buttons)
        abilities.keep(.key)
        abilities.keep(.scroll)
        abilities.keep(.typing)
        return abilities
    }

    private mutating func keep<Role: Sendable>(_ ability: Ability<Role>) {
        guard let role = try? require(ability) else { return }
        register(ability) { role }
    }
}
