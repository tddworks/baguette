import CoreGraphics

/// A phone's car: Apple's CarPlay Simulator, through its window titled for
/// that phone — the car's screen with the car's own controls around it
/// (connect, back, Home, Siri, a knob, media keys), all of it shown and
/// touched. See docs/features/carplay/design.md.
struct CarPlaySimulatorCar: Equatable, Sendable {
    let number: UInt32
    let frame: CGRect

    static let owner = "CarPlay Simulator"

    /// The phone's car among the Mac's windows, if CarPlay Simulator is
    /// playing it — never another app's window, nor another phone's car.
    static func pick(among windows: [HostWindow], phone name: String) -> CarPlaySimulatorCar? {
        windows.lazy
            .filter { $0.owner == owner && ($0.title == name || $0.title == "\(owner) - \(name)") && !$0.frame.isEmpty }
            .map { CarPlaySimulatorCar(number: $0.number, frame: $0.frame) }
            .first
    }
}
