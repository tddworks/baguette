import CoreGraphics

/// A phone's car: Apple's CarPlay Simulator, through its window titled for
/// that phone. The window holds the car's screen between a toolbar and the
/// car's own controls (back, Home, Siri, a knob, media keys).
/// See docs/features/carplay/design.md.
struct CarPlaySimulatorCar: Equatable, Sendable {
    let number: UInt32
    let frame: CGRect

    static let owner = "CarPlay Simulator"

    /// The strips around the car's screen, in points, measured on the
    /// *Standard* configuration. They don't scale with the window.
    private static let toolbar: CGFloat = 62
    private static let controls: CGFloat = 203
    private static let side: CGFloat = 10

    /// The phone's car among the Mac's windows, if CarPlay Simulator is
    /// playing it — never another app's window, nor another phone's car.
    static func pick(among windows: [HostWindow], phone name: String) -> CarPlaySimulatorCar? {
        windows.lazy
            .filter { $0.owner == owner && $0.title == "\(owner) - \(name)" }
            .map { CarPlaySimulatorCar(number: $0.number, frame: $0.frame) }
            .first { !$0.screenFrame.isEmpty }
    }

    /// The car's screen, in global screen points.
    var screenFrame: CGRect {
        let width = frame.width - 2 * Self.side
        let height = frame.height - Self.toolbar - Self.controls
        guard width > 0, height > 0 else { return .zero }
        return CGRect(x: frame.minX + Self.side, y: frame.minY + Self.toolbar, width: width, height: height)
    }

    /// The car's screen measured from the window's own corner — what a
    /// capture of the window crops to.
    var screenInWindow: CGRect {
        screenFrame.offsetBy(dx: -frame.minX, dy: -frame.minY)
    }
}
