import BaguetteDevice
import Foundation
import Mockable

/// What attaches a CarPlay display to a simulator: `CarPlayAttachment`
/// drives CoreSimulator and the guest directly; Simulator.app's
/// I/O → External Displays menu is the fallback where that can't work.
@Mockable
protocol ExternalDisplayPanel: Sendable {
    /// Whether a CarPlay display is attached, as this path can tell.
    var hasCarPlay: Bool { get }

    func enableCarPlay() throws

    /// Disabled → CarPlay, unconditionally. The cycle that clears a
    /// display left registered without a framebuffer behind it, where
    /// enabling alone is a no-op because the host already lists one.
    func recoverCarPlay() throws
}
