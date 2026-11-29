import Mockable

/// Apple's CarPlay Simulator on this Mac — the car for a phone on a cable.
@Mockable
protocol CarPlaySimulator: Sendable {
    /// The Mac's windows, as the window server lists them now.
    func windows() -> [HostWindow]

    /// Whether CarPlay Simulator is running.
    var isRunning: Bool { get }

    /// Launches CarPlay Simulator. It connects to the phone on the cable by
    /// itself — but only at launch: a running one that lost its car doesn't
    /// bring it back when opened again.
    func open() throws

    /// Quits CarPlay Simulator.
    func quit() throws

    /// The car's CarPlay session, read off its connection button; nil when
    /// the car's window shows none.
    func session(of car: CarPlaySimulatorCar) -> CarPlaySession?

    /// Presses the car's connection button: while disconnected, it starts
    /// CarPlay on the phone.
    func connect(_ car: CarPlaySimulatorCar) throws
}
