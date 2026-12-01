import Mockable
import Testing
@testable import BaguetteDevice

@Suite("ButtonLayout")
struct ButtonLayoutTests {
    @Test func `should find a button the device lays out by its name`() {
        let back = button("back", .remote)
        let layout = ButtonLayout([button("home", .remote), back])

        #expect(layout.button(named: "back")?.name == "back")
        #expect(layout.button(named: "back")?.placement == .remote)
    }

    @Test func `should find no button when the device lays out none by that name`() {
        let layout = ButtonLayout([button("power", .body)])

        #expect(layout.button(named: "siri") == nil)
    }

    @Test func `should keep the buttons in the order the device lays them out`() {
        let layout = ButtonLayout([button("power", .body), button("volume-up", .body), button("home", .toolbar)])

        #expect(layout.buttons.map(\.name) == ["power", "volume-up", "home"])
    }

    @Test func `should have no buttons when the device lays out none`() {
        #expect(ButtonLayout.none.buttons.isEmpty)
    }
}

/// A button named `name`, found at `placement`, that lands when pressed.
func button(_ name: String, _ placement: Placement, lands: Bool = true) -> MockButton {
    let button = MockButton()
    given(button).name.willReturn(name)
    given(button).placement.willReturn(placement)
    given(button).press(holding: .any).willReturn(lands)
    return button
}
