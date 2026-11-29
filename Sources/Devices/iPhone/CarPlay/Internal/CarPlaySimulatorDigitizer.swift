import BaguetteDevice
import CoreGraphics
import Foundation

/// A `Digitizer` played by the Mac's mouse on the car's screen in CarPlay
/// Simulator's window — so `DigitizerTouch` turns gestures into fingers
/// here exactly as it does for the phone's own glass. One finger only: a
/// mouse is one pointer.
final class CarPlaySimulatorDigitizer: Digitizer, @unchecked Sendable {
    private let car: @Sendable () -> CarPlaySimulatorCar?
    private let mouse: any Mouse
    private let lock = NSLock()
    private var pressed = false

    /// `car` is asked at every report: the user may move the window.
    init(car: @escaping @Sendable () -> CarPlaySimulatorCar?, mouse: any Mouse) {
        self.car = car
        self.mouse = mouse
    }

    func report(_ contacts: [Contact], touching: Bool, edge: DeviceEdge?) -> Bool {
        guard contacts.count == 1, let finger = contacts.first, let screen = car()?.screenFrame else {
            return false
        }
        let point = CGPoint(x: screen.minX + finger.x * screen.width, y: screen.minY + finger.y * screen.height)
        let kind: MouseEvent.Kind = lock.withLock {
            defer { pressed = touching }
            return touching ? (pressed ? .drag : .down) : .up
        }
        return mouse.perform([MouseEvent(kind, at: point)])
    }
}
