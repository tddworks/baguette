import Testing
import Foundation
import Mockable
@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// Display planes hang off the simulator as a plural aggregate. Callers
/// pick phone or carPlay, resolve a live binding, and take screen/input
/// from that same Display so framebuffer and HID cannot cross-wire.
@Suite("Displays")
struct DisplaysTests {

    private let carPlayBinding = DisplayBinding(
        kind: .carPlay,
        connectedScreenId: 204,
        portName: "com.apple.framebuffer.display",
        size: Size(width: 800, height: 480)
    )

    @Test func `should resolve a display plane to its live binding`() throws {
        let display = MockDisplay()
        given(display).kind.willReturn(.carPlay)
        given(display).resolve().willReturn(carPlayBinding)

        let binding = try display.resolve()

        #expect(binding == carPlayBinding)
        #expect(display.kind == .carPlay)
    }

    @Test func `should take screen and input from the same display`() {
        let display = MockDisplay()
        let screen = MockScreen()
        let input = InputMocks()
        given(display).screen().willReturn(screen)
        given(display).input().willReturn(input)

        #expect(display.screen() as? MockScreen === screen)
        #expect(display.input() as? InputMocks === input)
    }

    @Test func `should look up the phone display`() {
        let displays = MockDisplays()
        let phone = MockDisplay()
        given(phone).kind.willReturn(.phone)
        given(displays).phone.willReturn(phone)

        #expect(displays.phone.kind == .phone)
        #expect(displays.phone as? MockDisplay === phone)
    }

    @Test func `should offer a simulator's displays and its CarPlay`() {
        let sim = MockSimulator()
        let displays = MockDisplays()
        let carPlay = MockCarPlay()
        given(sim).displays().willReturn(displays)
        given(sim).carPlay().willReturn(carPlay)

        #expect(sim.displays() as? MockDisplays === displays)
        #expect(sim.carPlay() as? MockCarPlay === carPlay)
    }
}
