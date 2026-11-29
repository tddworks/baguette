import BaguetteDevice
import Foundation

/// The `carPlay` plane of a phone: CarPlay Simulator's window for it — the
/// car's screen and controls — streamed from that window, touched through the
/// Mac's mouse. No car, no plane: it fails closed.
struct CarPlaySimulatorDisplay: Display {
    let kind = DisplayKind.carPlay
    private let phone: String
    private let simulator: any CarPlaySimulator
    private let mouse: any Mouse
    private let makeScreen: @Sendable (@escaping @Sendable () -> CarPlaySimulatorCar?) -> any Screen

    init(
        phone: String, simulator: any CarPlaySimulator, mouse: any Mouse,
        screen: @escaping @Sendable (@escaping @Sendable () -> CarPlaySimulatorCar?) -> any Screen
    ) {
        self.phone = phone
        self.simulator = simulator
        self.mouse = mouse
        self.makeScreen = screen
    }

    /// The car's window, in points — what wire coordinates are measured in.
    func resolve() throws -> DisplayBinding {
        guard simulator.canCapture else { throw CarPlaySimulatorError.screenRecordingRequired }
        guard let car = car() else { throw FramebufferSelectionError.noMatchingFramebuffer(.carPlay) }
        return DisplayBinding(
            kind: .carPlay, connectedScreenId: car.number, portName: CarPlaySimulatorCar.owner,
            size: Size(width: Double(car.frame.width), height: Double(car.frame.height)))
    }

    func screen() -> any Screen { makeScreen(car) }

    func input() -> any HID {
        TouchOnly(touch: DigitizerTouch(digitizer: CarPlaySimulatorDigitizer(car: car, mouse: mouse)))
    }

    /// Asked afresh each time: the window may move, or go.
    private var car: @Sendable () -> CarPlaySimulatorCar? {
        let (simulator, phone) = (simulator, phone)
        return { CarPlaySimulatorCar.pick(among: simulator.windows(), phone: phone) }
    }
}
