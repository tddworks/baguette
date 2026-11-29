import BaguetteDevice
import Foundation

/// Production `ExternalDisplays` — attaches CarPlay only when the panel
/// says none is attached; recovering a display with nothing drawn behind
/// it is a separate, unconditional cycle.
final class HostExternalDisplays: ExternalDisplays, @unchecked Sendable {
    private let panel: any ExternalDisplayPanel
    private let lock = NSLock()
    private var enabledAfterSuccess = false

    init(panel: any ExternalDisplayPanel) {
        self.panel = panel
    }

    var isCarPlayConnected: Bool {
        if panel.hasCarPlay { return true }
        lock.lock()
        defer { lock.unlock() }
        return enabledAfterSuccess
    }

    func enableCarPlay() throws {
        if isCarPlayConnected { return }
        try panel.enableCarPlay()
        lock.lock()
        enabledAfterSuccess = true
        lock.unlock()
    }

    /// Deliberately does not consult the probe — see `ExternalDisplays`.
    /// The cached `enabledAfterSuccess` is reset first so a cycle that
    /// silently attaches nothing can't leave the probe insisting a
    /// display is there on the strength of a previous success.
    func reattachCarPlay() throws {
        lock.lock()
        enabledAfterSuccess = false
        lock.unlock()
        try panel.recoverCarPlay()
        lock.lock()
        enabledAfterSuccess = true
        lock.unlock()
    }
}
