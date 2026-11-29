import BaguetteDevice
import Foundation
import Mockable

/// The wiring between a simulated iPhone and the car it plays CarPlay on.
///
/// One member per irreducible host or guest call; the order they are made
/// in, and what each answer means, is `CarPlayAttachment`'s. The research
/// behind every step is in docs/features/carplay/design.md.
@Mockable
protocol CarConnection: Sendable {
    /// Whether this CoreSimulator can start a CarPlay session itself
    /// (`-[SimDevice enableCarPlay:error:]`). Older ones need Simulator.app.
    var supportsSession: Bool { get }

    /// The device's screens, as `simctl io enumerate` lists them.
    func screens() throws -> [ConnectedScreenRecord]

    /// Writes the car's description where the guest reads it when TVOut
    /// is plugged in.
    func describe(_ car: CarDisplay) throws

    /// The car's description is where the guest reads it.
    func isDescribed(_ car: CarDisplay) -> Bool

    /// The car's screen is plugged in.
    func isPowered(_ car: CarDisplay) -> Bool

    /// Builds the CarPlay touch digitizer in the guest.
    func buildDigitizer() throws

    /// Plugs the car's screen in or out — the hotplug is when the guest
    /// reads the description.
    func power(_ car: CarDisplay, on: Bool) throws

    /// Starts or ends the simulator's CarPlay session.
    func session(active: Bool) throws

    /// Restarts the guest's CarPlay dashboard, patched for what the
    /// simulator's CarKit lacks. It builds its session from the car
    /// display it finds at launch, so it must start after the hotplug.
    func relaunchDashboard() throws
}
