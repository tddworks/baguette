import Foundation
import Mockable

/// Plural aggregate hung off Simulator — indexes the device's own display
/// planes: the phone, and a foldable's panels. CarPlay's plane is the
/// `CarPlay` ability's `display`.
@Mockable
public protocol Displays: Sendable {
    var phone: any Display { get }

    /// The phone plane pinned to one of the device's own panels, the
    /// hinge not consulted. A foldable's page brings the other panel in
    /// while the hinge is still turning — the runtime lights the target
    /// panel as the sweep starts — so the stream it opens has to name
    /// its panel rather than follow the angle. On a single-panel device
    /// any pin is the one panel there is.
    func panel(_ panel: IntegratedPanel) -> any Display
}
