import BaguetteDevice
import Foundation

/// One simulator's Indigo HID client, opened on first use and kept, for
/// input that needs no services created first — every target it sends to
/// is one the guest registered itself. A press goes down, is held, and is
/// released whether or not the down's delivery is known; one that could
/// not even be built is not released.
final class IndigoConnection: @unchecked Sendable {
    private let udid: String
    private let host: any DeviceHost
    private let channel: any IndigoChannel
    private let wait: (UInt32) -> Void
    private var opened = false
    private let lock = NSLock()

    convenience init(udid: String, host: any DeviceHost) {
        self.init(udid: udid, host: host, channel: SimulatorKitIndigoChannel(), wait: { usleep($0) })
    }

    init(udid: String, host: any DeviceHost, channel: any IndigoChannel, wait: @escaping (UInt32) -> Void) {
        self.udid = udid
        self.host = host
        self.channel = channel
        self.wait = wait
    }

    /// `usage` down, held for `hold`, up, on `target`.
    func press(_ usage: HIDUsage, named name: String, holding hold: Hold, on target: UInt32) -> Bool {
        guard open() else { return false }
        trace("[hid] press \(name) page=\(usage.page) usage=\(usage.usage) target=\(target) hold=\(hold.microseconds)us")
        let down = channel.send(.usage(usage, operation: 1, target: target))
        guard down.built else {
            log("[hid] press \(name) — down message \(down == .unavailable ? "builder unresolved" : "build returned nil")")
            return false
        }
        if down == .delivered { wait(hold.microseconds) }
        let up = channel.send(.usage(usage, operation: 2, target: target))
        return down == .delivered && up == .delivered
    }

    /// `key` under its modifiers, on `target`.
    func key(_ key: KeyboardKey, modifiers: Set<KeyModifier>, holding hold: Hold, on target: UInt32) -> Bool {
        guard open() else { return false }
        return IndigoKeystroke(channel: channel, wait: wait).press(key, modifiers: modifiers, holding: hold, on: target)
    }

    private func open() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if opened { return true }
        guard let device = host.resolveDevice(udid: udid), channel.connect(to: device) else { return false }
        opened = true
        return true
    }
}
