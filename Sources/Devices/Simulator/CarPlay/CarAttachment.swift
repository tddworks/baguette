import BaguetteDevice
import Foundation
import Mockable

/// How a car gets plugged into a simulator: `TVOutCarAttachment` makes its
/// TVOut screen the car through CoreSimulator and the guest; Simulator.app's
/// I/O → External Displays menu is the fallback where that can't work.
@Mockable
protocol CarAttachment: Sendable {
    /// Whether a car is plugged in, as this path can tell.
    var hasCar: Bool { get }

    func attach() throws

    /// Plugs the car in afresh, unconditionally.
    func reattach() throws

    /// Returns once what follows plugging the car in has finished.
    func settle()
}
