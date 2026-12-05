import BaguetteDevice
import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("CarDescription")
struct CarDescriptionTests {
    @Test func `should advertise the car's pairing identity when the iPhone searches for CarPlay`() {
        let advertisement = CarAdvertisement(deviceID: "02:00:00:00:00:01", pairingID: "car", publicKey: Data(repeating: 0xab, count: 32))
        #expect(advertisement.entries["deviceid"] == "02:00:00:00:00:01")
        #expect(advertisement.entries["pi"] == "car")
        #expect(advertisement.entries["pk"] == String(repeating: "ab", count: 32))
        #expect(advertisement.entries["model"] == "Baguette")
    }

    @Test func `should request the car's screen size when the iPhone asks about its display`() throws {
        let car = try CarDescription(width: 1280, height: 720, deviceID: "02:00:00:00:00:01")
        let info = car.info
        let displays = try #require(info["displays"] as? [[String: Any]])
        #expect(displays.count == 1)
        #expect(displays[0]["widthPixels"] as? Int == 1280)
        #expect(displays[0]["heightPixels"] as? Int == 720)
        #expect(displays[0]["type"] as? Int == 110)
        #expect(info["name"] as? String == "Baguette")
        #expect(info["audioFormats"] == nil)
        #expect(info["hevcInfo"] == nil)
    }

    @Test func `should describe a square car screen with its corners kept clear when asked for one`() throws {
        let screen = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)
        let car = try CarDescription(screen: screen, deviceID: "car")
        let display = try #require((car.info["displays"] as? [[String: Any]])?.first)
        #expect(display["widthPixels"] as? Int == 1088)
        #expect(display["heightPixels"] as? Int == 1088)
        #expect(display["widthPhysical"] as? Int == 125)
        #expect(display["heightPhysical"] as? Int == 125)
        let view = try #require((display["viewAreas"] as? [[String: Any]])?.first)
        #expect(view["widthPixels"] as? Int == 1088)
        #expect(view["originXPixels"] as? Int == 0)
        let safe = try #require(view["safeArea"] as? [String: Any])
        #expect(safe["widthPixels"] as? Int == 1000)
        #expect(safe["heightPixels"] as? Int == 1000)
        #expect(safe["originXPixels"] as? Int == 44)
        #expect(safe["originYPixels"] as? Int == 44)
        #expect(safe["drawUIOutsideSafeArea"] as? Bool == true)
        #expect(display["initialViewArea"] as? Int == 0)
    }

    @Test func `should describe no view areas when the car screen has no corners to keep clear`() throws {
        let car = try CarDescription(screen: .standard, deviceID: "car")
        let display = try #require((car.info["displays"] as? [[String: Any]])?.first)
        #expect(display["widthPixels"] as? Int == 1280)
        #expect(display["widthPhysical"] as? Int == 200)
        #expect(display["viewAreas"] == nil)
    }

    @Test func `should refuse the car's screen size when it cannot fit a touch report`() {
        for (width, height) in [(0, 720), (1280, -1), (65536, 720)] {
            #expect(throws: (any Error).self) { try CarDescription(width: width, height: height, deviceID: "car") }
        }
    }

    @Test func `should place a finger on the car's screen when its normalized contact is supplied`() throws {
        let car = try CarDescription(width: 1280, height: 720, deviceID: "car")
        #expect(car.touch(.init(x: 0.5, y: 0.25), touching: true) == Data([0, 1, 0x80, 2, 0xb4, 0, 1, 0, 0, 0, 0, 0]))
        #expect(car.touch(.init(x: 0.5, y: 0.25), touching: false)[1] == 0)
    }

    @Test func `should keep a finger on the car's screen when its contact is beyond an edge`() throws {
        let car = try CarDescription(width: 1280, height: 720, deviceID: "car")
        #expect(car.touch(.init(x: -1, y: 2), touching: true).prefix(6) == Data([0, 1, 0, 0, 0xd0, 2]))
    }
}
