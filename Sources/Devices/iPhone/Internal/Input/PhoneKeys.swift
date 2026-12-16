import BaguetteDevice
import Foundation

/// `Key` for a device whose keys go to a `HIDKeyboard`: the reports a hand on
/// a keyboard makes — each modifier down, then the key, a hold, then every
/// key up. A modifier arrives as a report of its own before the key: the
/// phone reads Shift and the letter sent in one report as the bare letter.
struct PhoneKeys: Key {
    /// A report needs this long to be read before the next one: shorter, a
    /// modifier is gone before its key arrives.
    static let settle = 0.02

    private let keyboard: any HIDKeyboard
    private let pause: @Sendable (Double) -> Void

    init(keyboard: any HIDKeyboard, pause: @escaping @Sendable (Double) -> Void = { Thread.sleep(forTimeInterval: $0) }) {
        self.keyboard = keyboard
        self.pause = pause
    }

    func key(_ key: KeyboardKey, modifiers: Set<KeyModifier>, duration: Double) -> Bool {
        guard key.hidUsage.page == 7, let usage = UInt8(exactly: key.hidUsage.usage) else { return false }
        var down: [UInt8] = []
        var sent = true
        for modifier in modifiers.sorted(by: { $0.hidUsage.usage < $1.hidUsage.usage }) {
            guard let held = UInt8(exactly: modifier.hidUsage.usage) else { return false }
            down.append(held)
            sent = sent && keyboard.keys(down)
            pause(Self.settle)
        }
        down.append(usage)
        sent = sent && keyboard.keys(down)
        pause(max(duration, Self.settle))
        // Every key up, even after a failure: a stuck key types on its own.
        let released = keyboard.keys([])
        return sent && released
    }
}
