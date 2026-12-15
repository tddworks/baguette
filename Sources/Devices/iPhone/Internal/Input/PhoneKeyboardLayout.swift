import BaguetteDevice
import Foundation

/// How a phone reads the key codes of the keyboard baguette plugs into it.
/// A HID keyboard sends physical keys; iOS turns them into characters with
/// the layout of its hardware keyboard setting (Settings, General, Keyboard,
/// Hardware Keyboard), which follows the phone's region until it is changed.
/// `us` is what `KeyboardKey` describes; the others are the same keys read
/// another way, so text typed on them goes through the keys that produce it.
enum PhoneKeyboardLayout: String, Sendable, CaseIterable {
    case us
    case frenchAzerty = "azerty"

    /// `BAGUETTE_PHONE_KEYBOARD` names the layout (`us`, `azerty`); anything
    /// else is `us`.
    init(environment: [String: String]) {
        let name = environment["BAGUETTE_PHONE_KEYBOARD"]?.lowercased()
        self = Self.allCases.first { $0.rawValue == name || (name == "fr" && $0 == .frenchAzerty) } ?? .us
    }

    /// The keystrokes that type `text`, or nil when one character can't be
    /// typed on this layout.
    func keystrokes(_ text: String, duration: Double) -> [Keystroke]? {
        var out: [Keystroke] = []
        out.reserveCapacity(text.count)
        for character in text {
            guard let strokes = strokes(for: character) else { return nil }
            out += strokes.map { Keystroke(key: $0.key, modifiers: $0.modifiers, duration: duration) }
        }
        return out
    }

    private typealias Stroke = (key: KeyboardKey, modifiers: Set<KeyModifier>)

    private func strokes(for character: Character) -> [Stroke]? {
        switch self {
        case .us:
            return KeyboardKey.decompose(character: character).map { [$0] }
        case .frenchAzerty:
            return Self.azerty(character)
        }
    }

    // MARK: - French (AZERTY)

    /// The keys that make a letter where AZERTY moves it from the US spot.
    private static let azertyLetterCodes: [Character: String] = [
        "a": "KeyQ", "q": "KeyA", "z": "KeyW", "w": "KeyZ", "m": "Semicolon",
    ]

    /// Symbols AZERTY puts on another key, by the character they type.
    /// Measured on an iPhone 12, iOS 27.0.1 with its hardware keyboard set to
    /// French. A dead key (`^`, `` ` ``, `~`) types nothing until the next
    /// key: a Space after it leaves the bare character.
    private static let azertySymbols: [Character: Recipe] = [
        " ": Recipe("Space"),
        ",": Recipe("KeyM"), "?": Recipe("KeyM", .shift),
        ";": Recipe("Comma"), ".": Recipe("Comma", .shift),
        ":": Recipe("Period"), "/": Recipe("Period", .shift),
        "=": Recipe("Slash"), "+": Recipe("Slash", .shift),
        "&": Recipe("Digit1"), "\"": Recipe("Digit3"), "'": Recipe("Digit4"),
        "(": Recipe("Digit5"), "!": Recipe("Digit8"), ")": Recipe("Minus"),
        "-": Recipe("Equal"), "_": Recipe("Equal", .shift),
        "^": Recipe("BracketLeft", dead: true), "$": Recipe("BracketRight"), "*": Recipe("BracketRight", .shift),
        "%": Recipe("Quote", .shift),
        "<": Recipe("Backquote"), ">": Recipe("Backquote", .shift),
        "`": Recipe("Backslash", dead: true),
        "@": Recipe("Backslash", .option), "#": Recipe("Backslash", .shift, .option),
        "{": Recipe("Digit5", .option), "}": Recipe("Minus", .option),
        "[": Recipe("Digit5", .shift, .option), "]": Recipe("Minus", .shift, .option),
        "\\": Recipe("Period", .shift, .option), "|": Recipe("KeyL", .shift, .option),
        "~": Recipe("KeyN", .option, dead: true),
    ]

    private struct Recipe {
        let code: String
        let modifiers: Set<KeyModifier>
        let dead: Bool

        init(_ code: String, _ modifiers: KeyModifier..., dead: Bool = false) {
            self.code = code
            self.modifiers = Set(modifiers)
            self.dead = dead
        }
    }

    private static func azerty(_ character: Character) -> [Stroke]? {
        func key(_ code: String) -> KeyboardKey? { KeyboardKey.from(wireCode: code) }
        if let recipe = azertySymbols[character] {
            guard let pressed = key(recipe.code), let space = key("Space") else { return nil }
            var strokes: [Stroke] = [(pressed, recipe.modifiers)]
            if recipe.dead { strokes.append((space, Set<KeyModifier>())) }
            return strokes
        }
        // Digits are the shifted top row: unshifted it types symbols.
        if character.isASCII, character.isNumber {
            guard let digit = key("Digit\(character)") else { return nil }
            return [(digit, Set<KeyModifier>([.shift]))]
        }
        guard character.isASCII, character.isLetter else { return nil }
        let lower = Character(character.lowercased())
        let code = azertyLetterCodes[lower] ?? "Key\(lower.uppercased())"
        guard let letter = key(code) else { return nil }
        return [(letter, character.isUppercase ? Set<KeyModifier>([.shift]) : Set<KeyModifier>())]
    }
}

/// `Typing` for a phone: each character its keystrokes on the phone's
/// keyboard layout, in order. Text with a character the layout can't type is
/// refused whole, before any key.
struct LayoutTyping: Typing {
    private let key: any Key
    private let layout: PhoneKeyboardLayout

    init(key: any Key, layout: PhoneKeyboardLayout) {
        self.key = key
        self.layout = layout
    }

    func type(_ text: String) -> Bool {
        guard let strokes = layout.keystrokes(text, duration: KeystrokeTyping.keyHold) else { return false }
        return strokes.allSatisfy { $0.execute(on: key) }
    }
}
