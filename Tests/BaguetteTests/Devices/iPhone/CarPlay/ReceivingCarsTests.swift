import BaguetteDevice
import Foundation
import Mockable
import Testing
@testable import BaguetteDeviceFamilies

@Suite("ReceivingCars")
struct ReceivingCarsTests {
    @Test func `should explain the missing identity when a native car cannot authenticate`() {
        let car = ReceivingCars(make: { _, _, _ in throw NativeCarPlayError.identityDirectoryMissing })
            .car(phone: "phone", directory: nil)
        #expect(throws: NativeCarPlayError.identityDirectoryMissing) { try car.attach() }
    }

    @Test func `should share one car when the same iPhone is looked up again`() {
        let cars = ReceivingCars(make: { _, _, _ in MockReceivingCar() })
        let first = cars.car(phone: "phone", directory: URL(fileURLWithPath: "/identity"))
        let second = cars.car(phone: "phone", directory: URL(fileURLWithPath: "/identity"))
        #expect(first === second)
    }

    @Test func `should keep separate cars when two iPhones are connected`() {
        let cars = ReceivingCars(make: { _, _, _ in MockReceivingCar() })
        #expect(cars.car(phone: "first", directory: nil) !== cars.car(phone: "second", directory: nil))
    }

    @Test func `should keep separate cars when their accessory identities differ`() {
        let cars = ReceivingCars(make: { _, _, _ in MockReceivingCar() })
        #expect(cars.car(phone: "phone", directory: URL(fileURLWithPath: "/one")) !==
                cars.car(phone: "phone", directory: URL(fileURLWithPath: "/two")))
    }
}
