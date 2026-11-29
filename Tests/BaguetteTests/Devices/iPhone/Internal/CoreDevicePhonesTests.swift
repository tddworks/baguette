import BaguetteDevice
import Foundation
import Mockable
import Testing
@testable import BaguetteDeviceFamilies

@Suite("CoreDevicePhone CarPlay")
struct CoreDevicePhonesCarPlayTests {
    private let phone = PhysicalPhone(udid: "phone", name: "iPhone", productType: "iPhone14,3", marketingName: "iPhone 13 Pro Max",
                                      platform: .iOS, state: .ready, coreDeviceIdentifier: nil)

    @Test func `should register Baguette's car when native CarPlay is selected for an iPhone`() throws {
        let device = CoreDevicePhone(phone, devicectl: Devicectl(), carPlayRoute: .native(directory: nil))
        #expect(try device.require(.carPlay) is ReceiverCarPlay)
    }

    @Test func `should register Apple's car when native CarPlay is not selected`() throws {
        let device = CoreDevicePhone(phone, devicectl: Devicectl(), carPlayRoute: .simulator)
        #expect(try device.require(.carPlay) is PhoneCarPlay)
    }

    @Test func `should share the car when the same physical iPhone is looked up twice`() throws {
        let cars = ReceivingCars(make: { _, _ in MockReceivingCar() })
        let one = CoreDevicePhone(phone, devicectl: Devicectl(), carPlayRoute: .native(directory: nil), receivingCars: cars)
        let two = CoreDevicePhone(phone, devicectl: Devicectl(), carPlayRoute: .native(directory: nil), receivingCars: cars)
        let first = try #require(try one.require(.carPlay) as? ReceiverCarPlay)
        let second = try #require(try two.require(.carPlay) as? ReceiverCarPlay)
        #expect(first === second)
    }
}
