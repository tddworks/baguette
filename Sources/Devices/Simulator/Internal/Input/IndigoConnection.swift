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
        return press(
            name, down: .usage(usage, operation: 1, target: target),
            up: .usage(usage, operation: 2, target: target), holding: hold)
    }

    /// The simulator's own button message `code` down, held for `hold`, up,
    /// on `target`.
    func pressButton(_ code: UInt32, named name: String, holding hold: Hold, on target: UInt32) -> Bool {
        guard open() else { return false }
        trace("[hid] press \(name) via button message code=\(code) target=\(target) hold=\(hold.microseconds)us")
        return press(
            name, down: .button(code: code, direction: 1, target: target),
            up: .button(code: code, direction: 2, target: target), holding: hold)
    }

    private func press(_ name: String, down: IndigoMessage, up: IndigoMessage, holding hold: Hold) -> Bool {
        let downSent = channel.send(down)
        guard downSent.built else {
            log("[hid] press \(name) — down message \(downSent == .unavailable ? "builder unresolved" : "build returned nil")")
            return false
        }
        if downSent == .delivered { wait(hold.microseconds) }
        let upSent = channel.send(up)
        return downSent == .delivered && upSent == .delivered
    }

    /// The headset's head put at `pose`; `true` only when the simulator
    /// confirmed it.
    func place(_ pose: PalomaPose) -> Bool {
        guard open() else { return false }
        trace("[hid] pose \(pose.pose)")
        let sent = channel.send(.pose(pose))
        if sent != .delivered { log("[hid] pose — \(sent)") }
        return sent == .delivered
    }

    /// The headset's gaze and hands, one frame after another, `interval`
    /// microseconds apart; `true` only when the simulator confirmed every
    /// one. A frame that fails ends the stream.
    func stream(_ frames: [PalomaHands], every interval: UInt32) -> Bool {
        guard open() else { return false }
        for (index, frame) in frames.enumerated() {
            if index > 0 { wait(interval) }
            let sent = channel.send(.hands(frame))
            guard sent == .delivered else {
                log("[hid] hands — frame \(index) of \(frames.count) \(sent)")
                return false
            }
        }
        return true
    }

    /// Wait `microseconds` between frames a caller sends one at a time.
    func pause(_ microseconds: UInt32) { wait(microseconds) }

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
