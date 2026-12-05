import BaguetteDevice
import Foundation
import IOSurface

struct ReceiverDisplay: Display {
    let kind = DisplayKind.carPlay
    let car: @Sendable () -> (any ReceivingCar)?
    /// A viewer's screen of the car — one that follows the car when it is replaced.
    let view: @Sendable () -> any Screen
    func resolve() throws -> DisplayBinding {
        guard let car = car(), car.hasPicture, let size = car.size else { throw NativeCarPlayError.noPicture }
        return DisplayBinding(kind: .carPlay, connectedScreenId: 0, portName: "CarPlay receiver", size: size)
    }
    func screen() -> any Screen { view() }
    func input() -> any HID { TouchOnly(touch: DigitizerTouch(digitizer: ReceiverDigitizer(car: car))) }
}

struct ReceiverDigitizer: Digitizer {
    let car: @Sendable () -> (any ReceivingCar)?
    func report(_ contacts: [Contact], touching: Bool, edge: DeviceEdge?) -> Bool {
        guard contacts.count == 1, let car = car(), car.hasPicture else { return false }
        return car.report(contacts, touching: touching, edge: edge)
    }
}

final class MissingCarScreen: Screen, @unchecked Sendable {
    func start(onFrame: @escaping @Sendable (IOSurface) -> Void) throws { throw NativeCarPlayError.noPicture }
    func stop() {}
}
