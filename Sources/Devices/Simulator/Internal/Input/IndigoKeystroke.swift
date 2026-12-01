import BaguetteDevice
import Foundation

/// One key, held under its modifiers, sent as HID usages to one Indigo
/// target. Modifiers go down in a fixed order and come up in reverse, and
/// every usage that went down is released, whether or not its delivery is
/// known: a latched modifier would follow the user into every key after it.
struct IndigoKeystroke {
    let channel: any IndigoChannel
    let wait: (UInt32) -> Void

    func press(_ key: KeyboardKey, modifiers: Set<KeyModifier>, holding hold: Hold, on target: UInt32) -> Bool {
        // Sorted so the down/up order is deterministic; the guest doesn't
        // care, but tests and logs become reproducible.
        let mods = modifiers.sorted { $0.rawValue < $1.rawValue }
        trace(
            "[hid] key page=\(key.hidUsage.page) usage=\(key.hidUsage.usage) modifiers=\(mods.map(\.rawValue)) "
                + "target=\(target) hold=\(hold.microseconds)us")

        func press(_ usage: HIDUsage, while action: () -> Bool) -> Bool {
            let down = channel.send(.usage(usage, operation: 1, target: target))
            guard down.built else {
                if down == .unavailable { log("[hid] key — IndigoHIDMessageForHIDArbitrary unresolved") }
                return false
            }
            let performed = down == .delivered && action()
            let up = channel.send(.usage(usage, operation: 2, target: target))
            guard up.built else { return false }
            return performed && up == .delivered
        }
        func pressModifiers(_ remaining: ArraySlice<KeyModifier>) -> Bool {
            if let modifier = remaining.first {
                return press(modifier.hidUsage) { pressModifiers(remaining.dropFirst()) }
            }
            return press(key.hidUsage) {
                wait(hold.microseconds)
                return true
            }
        }
        return pressModifiers(mods[...])
    }
}
