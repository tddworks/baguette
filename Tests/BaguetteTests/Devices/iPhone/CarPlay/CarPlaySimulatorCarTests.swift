import CoreGraphics
import Testing
@testable import BaguetteDeviceFamilies

/// Apple's CarPlay Simulator plays the car for a phone on a cable; its
/// window, titled for that phone, holds the car's screen between a toolbar
/// and the car's own controls.
@Suite("CarPlaySimulatorCar")
struct HeadUnitWindowTests {

    private let car = HostWindow(
        number: 6758, owner: "CarPlay Simulator", title: "CarPlay Simulator - Test iPhone",
        frame: CGRect(x: 2543, y: 845, width: 760, height: 708))

    @Test func `should find the phone's car among the Mac's windows by its title`() {
        let others = [
            HostWindow(number: 1, owner: "Finder", title: "Test iPhone", frame: .zero),
            HostWindow(number: 2, owner: "CarPlay Simulator", title: "", frame: CGRect(x: 0, y: 0, width: 2560, height: 30)),
            car,
        ]

        #expect(CarPlaySimulatorCar.pick(among: others, phone: "Test iPhone")?.number == 6758)
    }

    @Test func `should find no car when CarPlay Simulator plays it for another phone`() {
        #expect(CarPlaySimulatorCar.pick(among: [car], phone: "Work iPhone") == nil)
    }

    @Test func `should not take another app's window with the same title for the car`() {
        let impostor = HostWindow(number: 9, owner: "Preview", title: "CarPlay Simulator - Test iPhone", frame: car.frame)

        #expect(CarPlaySimulatorCar.pick(among: [impostor], phone: "Test iPhone") == nil)
    }

    @Test func `should place the car's screen between the toolbar and the car's controls`() {
        let window = CarPlaySimulatorCar.pick(among: [car], phone: "Test iPhone")

        #expect(window?.screenFrame == CGRect(x: 2553, y: 907, width: 740, height: 443))
    }

    /// What a window capture crops to: the same screen, measured from the
    /// window's own corner.
    @Test func `should place the car's screen within its window for a window capture`() {
        let window = CarPlaySimulatorCar.pick(among: [car], phone: "Test iPhone")

        #expect(window?.screenInWindow == CGRect(x: 10, y: 62, width: 740, height: 443))
    }

    @Test func `should keep the car's screen inside the window when the window is resized`() {
        let bigger = HostWindow(number: 7, owner: "CarPlay Simulator", title: "CarPlay Simulator - Test iPhone",
                                frame: CGRect(x: 0, y: 0, width: 1260, height: 1008))

        #expect(CarPlaySimulatorCar.pick(among: [bigger], phone: "Test iPhone")?.screenFrame
            == CGRect(x: 10, y: 62, width: 1240, height: 743))
    }

    @Test func `should find no car in a window too small to hold its screen`() {
        let collapsed = HostWindow(number: 8, owner: "CarPlay Simulator", title: "CarPlay Simulator - Test iPhone",
                                   frame: CGRect(x: 0, y: 0, width: 760, height: 200))

        #expect(CarPlaySimulatorCar.pick(among: [collapsed], phone: "Test iPhone") == nil)
    }
}
