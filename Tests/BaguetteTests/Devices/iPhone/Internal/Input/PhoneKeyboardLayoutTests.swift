import BaguetteDevice
import Foundation
import Testing
@testable import Baguette
@testable import BaguetteDeviceFamilies

/// Text on a phone is typed through the keys its hardware keyboard layout
/// makes that character with.
@Suite("PhoneKeyboardLayout")
struct PhoneKeyboardLayoutTests {
    /// One keystroke: the key's HID usage, and its modifiers.
    private struct Press: Equatable {
        let usage: UInt32
        let modifiers: Set<KeyModifier>
    }

    /// The keystroke of a wire code (`KeyA`) with the modifiers named.
    private func press(_ code: String, _ modifiers: KeyModifier...) -> Press {
        Press(usage: KeyboardKey.from(wireCode: code)!.hidUsage.usage, modifiers: Set(modifiers))
    }

    private func typed(_ text: String, on layout: PhoneKeyboardLayout) -> [Press]? {
        layout.keystrokes(text, duration: 0)?.map { Press(usage: $0.key.hidUsage.usage, modifiers: $0.modifiers) }
    }

    @Test func `should read the layout from the environment, defaulting to US`() {
        #expect(PhoneKeyboardLayout(environment: [:]) == .us)
        #expect(PhoneKeyboardLayout(environment: ["BAGUETTE_PHONE_KEYBOARD": "azerty"]) == .frenchAzerty)
        #expect(PhoneKeyboardLayout(environment: ["BAGUETTE_PHONE_KEYBOARD": "FR"]) == .frenchAzerty)
        #expect(PhoneKeyboardLayout(environment: ["BAGUETTE_PHONE_KEYBOARD": "dvorak"]) == .us)
    }

    @Test func `should type on the US layout as a US keyboard does`() {
        #expect(typed("aA1!", on: .us) == [press("KeyA"), press("KeyA", .shift), press("Digit1"), press("Digit1", .shift)])
    }

    @Test func `should refuse text a layout can't type, before any key`() {
        #expect(typed("ok é", on: .us) == nil)
        #expect(typed("ok é", on: .frenchAzerty) == nil)
    }

    @Test func `should swap the letters AZERTY moves`() {
        #expect(typed("azqwm", on: .frenchAzerty) == [press("KeyQ"), press("KeyW"), press("KeyA"), press("KeyZ"), press("Semicolon")])
        #expect(typed("Zb", on: .frenchAzerty) == [press("KeyW", .shift), press("KeyB")])
    }

    @Test func `should type digits shifted, as AZERTY's top row types symbols`() {
        #expect(typed("42", on: .frenchAzerty) == [press("Digit4", .shift), press("Digit2", .shift)])
        #expect(typed("0", on: .frenchAzerty) == [press("Digit0", .shift)])
    }

    @Test func `should reach AZERTY punctuation through its own keys`() {
        #expect(typed(",?.;:", on: .frenchAzerty)
                == [press("KeyM"), press("KeyM", .shift), press("Comma", .shift), press("Comma"), press("Period")])
        #expect(typed("@#", on: .frenchAzerty) == [press("Backslash", .option), press("Backslash", .option, .shift)])
        #expect(typed("{[]}", on: .frenchAzerty)
                == [press("Digit5", .option), press("Digit5", .option, .shift), press("Minus", .option, .shift), press("Minus", .option)])
        #expect(typed("\\|", on: .frenchAzerty) == [press("Period", .option, .shift), press("KeyL", .option, .shift)])
    }

    @Test func `should follow a dead key with a Space so only its character is left`() {
        #expect(typed("^", on: .frenchAzerty) == [press("BracketLeft"), press("Space")])
        #expect(typed("`~", on: .frenchAzerty) == [press("Backslash"), press("Space"), press("KeyN", .option), press("Space")])
    }

    @Test func `should type a space as a space on both layouts`() {
        #expect(typed(" ", on: .us) == [press("Space")])
        #expect(typed(" ", on: .frenchAzerty) == [press("Space")])
    }
}
