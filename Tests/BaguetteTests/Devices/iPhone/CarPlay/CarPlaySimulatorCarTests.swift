import CoreGraphics
import Testing
@testable import BaguetteDeviceFamilies

/// Apple's CarPlay Simulator plays the car for a phone on a cable, in its
/// window titled for that phone.
@Suite("CarPlaySimulatorCar")
struct HeadUnitWindowTests {

    @Test func `should find the phone's car when CarPlay Simulator titles its window with only the phone name`() {
        let window = HostWindow(number: 42, owner: "CarPlay Simulator", title: "han’s iPhone",
                                frame: CGRect(x: 0, y: 0, width: 760, height: 708))
        #expect(CarPlaySimulatorCar.pick(among: [window], phone: "han’s iPhone")?.number == 42)
    }

    @Test func `should find no car when the plain window title belongs to another phone`() {
        let window = HostWindow(number: 42, owner: "CarPlay Simulator", title: "Work iPhone",
                                frame: CGRect(x: 0, y: 0, width: 760, height: 708))
        #expect(CarPlaySimulatorCar.pick(among: [window], phone: "iPhone") == nil)
    }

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

    @Test func `should find no car in a window too small to hold its screen`() {
        let collapsed = HostWindow(number: 8, owner: "CarPlay Simulator", title: "CarPlay Simulator - Test iPhone",
                                   frame: CGRect(x: 0, y: 0, width: 760, height: 0))

        #expect(CarPlaySimulatorCar.pick(among: [collapsed], phone: "Test iPhone") == nil)
    }
}
