import Foundation
import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDevice

@Suite("Abilities")
struct AbilitiesTests {
    @Test func `should refuse an ability the device never registered`() {
        var table = Abilities(device: "iPhone 18 Pro Max")
        table.register(.shake) { MockShake() }

        #expect(throws: DeviceError.unable(ability: "location", device: "iPhone 18 Pro Max")) {
            try table.require(.location)
        }
    }

    @Test func `should hand back the role registered for an ability`() throws {
        let location = MockLocation()
        var table = Abilities(device: "iPhone 17 Pro")
        table.register(.location) { location }

        let found = try table.require(.location)

        #expect(found as AnyObject === location)
    }

    @Test func `should play a role by another's when that one plays it too`() throws {
        let surface = InputMocks()
        var table = Abilities(device: "iPhone 17")
        table.register(.touch) { surface as any Touch }
        table.register(.hand, playedBy: .touch)

        #expect(try table.require(.hand) as AnyObject === surface)
        #expect(table.names == ["touch", "hand"])
    }

    @Test func `should refuse a role by name when the one it is played by does not play it`() {
        var table = Abilities(device: "CarPlay")
        table.register(.touch) { MockTouch() as any Touch }
        table.register(.hand, playedBy: .touch)

        #expect(throws: DeviceError.unable(ability: "hand", device: "CarPlay")) {
            try table.require(.hand)
        }
    }

    @Test func `should build a fresh role each time an ability is asked for`() throws {
        var table = Abilities(device: "iPhone 17 Pro")
        table.register(.location) { MockLocation() }

        let first = try table.require(.location)
        let second = try table.require(.location)

        #expect(first as AnyObject !== second as AnyObject)
    }

    @Test func `should name the abilities in the order they were registered`() {
        var table = Abilities(device: "iPhone 17 Pro")
        table.register(.shake) { MockShake() }
        table.register(.location) { MockLocation() }

        #expect(table.names == ["shake", "location"])
    }

    @Test func `should name an ability once when it is registered twice`() throws {
        let second = MockLocation()
        var table = Abilities(device: "iPhone 17 Pro")
        table.register(.location) { MockLocation() }
        table.register(.location) { second }

        #expect(table.names == ["location"])
        #expect(try table.require(.location) as AnyObject === second)
    }
}
