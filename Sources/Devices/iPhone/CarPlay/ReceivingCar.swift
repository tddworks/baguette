import BaguetteDevice
import Foundation
import Mockable

/// Baguette playing the car for one physical iPhone. Its screen and input
/// stay together, so a CarPlay gesture can never fall through to the phone.
@Mockable
protocol ReceivingCar: AnyObject, Sendable {
    var hasPicture: Bool { get }
    var size: Size? { get }
    func attach() throws
    func stop()
    func screen() -> any Screen
    func report(_ contacts: [Contact], touching: Bool, edge: DeviceEdge?) -> Bool
}
