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

    /// Whether CarPlay's dashboard is showing — its wallpaper app runs only
    /// once the dashboard has its session, which carkitd builds from the
    /// car's description seconds after the session starts.
    func isDashboardShowing() -> Bool

    /// Removes the car's description once the hotplug and the session have
    /// read it. A carkitd that starts while it exists — at the next boot —
    /// loops at full CPU once a car is attached.
    func withdrawDescription(_ car: CarDisplay) throws

    /// The car's screen is plugged in. Only baguette powers TVOut, so this
    /// is the attached car.
    func isPowered(_ car: CarDisplay) -> Bool

    /// Builds the CarPlay touch digitizer in the guest.
    func buildDigitizer() throws

    /// Plugs the car's screen in or out — the hotplug is when the guest
    /// reads the description.
    func power(_ car: CarDisplay, on: Bool) throws

    /// Starts the simulator's CarPlay session; harmless when one is
    /// running. Never end one: asking the guest's bridge to end a session
    /// that isn't running poisons it, and it then refuses every request.
    func startSession() throws


    /// Arms the patch for what the simulator's CarKit lacks, so every
    /// CarPlay app the guest launches from now on carries it. The CarPlay
    /// app isn't running until a session starts, so arming first is enough:
    /// nothing is ever restarted.
    func patchDashboard() throws
}
