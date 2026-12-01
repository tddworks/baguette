import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDevice

@Suite("Press")
struct PressTests {
    private func dispatch(_ line: String, to layout: ButtonLayout, on device: String = "iPhone 17") -> String {
        var input = Abilities.input(of: device, touch: MockTouch())
        input.register(.buttons) { layout }
        return GestureDispatcher(input: input).dispatch(line: line)
    }

    @Test func `should press the button the user named, held for its duration`() {
        let volumeUp = button("volume-up", .body)

        #expect(dispatch(#"{"type":"button","button":"volume-up","duration":0.5}"#,
                         to: ButtonLayout([button("power", .body), volumeUp])) == #"{"ok":true}"#)
        verify(volumeUp).press(holding: .value(Hold(seconds: 0.5))).called(1)
    }

    @Test func `should press a button with a short tap when no duration is sent`() {
        let back = button("back", .remote)

        _ = dispatch(#"{"type":"button","button":"back"}"#, to: ButtonLayout([back]))

        verify(back).press(holding: .value(.tap)).called(1)
    }

    @Test func `should refuse a button the device doesn't have, naming it`() {
        let select = button("select", .remote)

        #expect(dispatch(#"{"type":"button","button":"siri"}"#, to: ButtonLayout([select]), on: "Apple TV")
            == #"{"ok":false,"error":"Apple TV can't do siri"}"#)
        verify(select).press(holding: .any).called(0)
    }

    @Test func `should refuse a press on a device with no buttons, naming the ability`() {
        let ack = GestureDispatcher(input: .input(of: "CarPlay", touch: MockTouch()))
            .dispatch(line: #"{"type":"button","button":"home"}"#)

        #expect(ack == #"{"ok":false,"error":"CarPlay can't do buttons"}"#)
    }

    @Test func `should report a press that did not land`() {
        let ack = dispatch(#"{"type":"button","button":"power"}"#,
                           to: ButtonLayout([button("power", .body, lands: false)]))

        #expect(ack != #"{"ok":true}"#)
    }

    @Test func `should refuse a press that names no button`() {
        #expect(throws: GestureError.missingField("button")) { try Press.parse([:]) }
    }

    @Test func `should read a press by the button named and how long it is held`() throws {
        #expect(try Press.parse(["button": "play-pause", "duration": 2])
            == Press(button: "play-pause", hold: Hold(seconds: 2)))
    }
}
