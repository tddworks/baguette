import Foundation
import Testing
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// The car a simulator's CarPlay is drawn on: the profile's TVOut screen,
/// described to the guest so backboardd treats it as a car display.
@Suite("CarDisplay")
struct CarDisplayTests {

    private let phone = ConnectedScreenRecord(
        screenId: 1, name: "LCD", screenType: .integrated, size: Size(width: 1320, height: 2868))
    private let tvOut = ConnectedScreenRecord(
        screenId: 2, name: "TVOut", screenType: .tvOut, size: Size(width: 720, height: 480))
    private let wireless = ConnectedScreenRecord(
        screenId: 3, name: "Wireless", screenType: .carPlay, size: Size(width: 720, height: 480))

    @Test func `should drive the car on the TVOut screen rather than the screen typed CarPlay`() {
        let car = CarDisplay.among([phone, wireless, tvOut])

        #expect(car == CarDisplay(screenId: 2, size: Size(width: 720, height: 480)))
    }

    @Test func `should find no car when the device has no TVOut screen`() {
        #expect(CarDisplay.among([phone, wireless]) == nil)
    }

    @Test func `should describe a touch-screen car of the screen's own size to the guest`() throws {
        let car = CarDisplay(screenId: 2, size: Size(width: 720, height: 480))

        let described = try PropertyListSerialization.propertyList(
            from: try car.description(), format: nil) as? NSDictionary

        #expect(described == [
            "stark": true, "hasTouchScreen": true, "width": 720, "height": 480,
        ] as NSDictionary)
    }

    @Test func `should keep the car description where the guest's backboardd looks for it`() {
        let data = URL(fileURLWithPath: "/sims/ABC/data")

        #expect(CarDisplay.descriptionFile(inDeviceData: data).path
            == "/sims/ABC/data/Library/Application Support/Simulator/extended_display.plist")
    }
}
