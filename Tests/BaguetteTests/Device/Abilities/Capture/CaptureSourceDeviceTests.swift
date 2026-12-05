import Foundation
import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDevice

/// A display source bound to any device — a simulator's planes, or a
/// physical phone that has only its own screen.
@Suite("CaptureSource on a device")
struct CaptureSourceDeviceTests {
    @Test func `should enable CarPlay once when binding a device's screen and input together`() throws {
        let carPlay = MockDisplay()
        given(carPlay).resolve().willReturn(DisplayBinding(
            kind: .carPlay, connectedScreenId: 2,
            portName: "com.apple.framebuffer.display", size: Size(width: 800, height: 480)))
        given(carPlay).screen().willReturn(MockScreen())
        given(carPlay).input().willReturn(InputMocks())
        let carPlayRole = MockCarPlay()
        given(carPlayRole).display.willReturn(carPlay)
        given(carPlayRole).attach().willReturn()
        var abilities = Abilities(device: "iPhone 17 Pro")
        abilities.register(.carPlay) { carPlayRole }

        let bound = try CaptureSource(kind: .carPlay, attachCarPlay: true).bind(to: device(abilities))

        _ = try #require(bound.input).require(.touch)
        verify(carPlayRole).attach().called(1)
    }

    @Test func `should attach a car with the model's screen when the source names one`() throws {
        let carPlay = MockDisplay()
        given(carPlay).resolve().willReturn(DisplayBinding(
            kind: .carPlay, connectedScreenId: 0, portName: "car", size: Size(width: 1088, height: 1088)))
        given(carPlay).screen().willReturn(MockScreen())
        given(carPlay).input().willReturn(InputMocks())
        let carPlayRole = MockCarPlay()
        given(carPlayRole).display.willReturn(carPlay)
        given(carPlayRole).attach(screen: .any).willReturn()
        var abilities = Abilities(device: "iPhone 17 Pro")
        abilities.register(.carPlay) { carPlayRole }
        let square = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)

        _ = try CaptureSource(kind: .carPlay, attachCarPlay: true, carScreen: square).bind(to: device(abilities))

        verify(carPlayRole).attach(screen: .value(square)).called(1)
        verify(carPlayRole).attach().called(0)
    }

    @Test func `should stream a device that shows a screen but takes no touches, with no input`() throws {
        var abilities = Abilities(device: "Test iPhone")
        abilities.register(.screen) { MockScreen() }

        let bound = try CaptureSource(kind: .phone, attachCarPlay: false).bind(to: device(abilities))

        #expect(bound.input == nil)
    }

    @Test func `should show a device's own screen when the source is the phone plane`() throws {
        let screen = MockScreen()
        var abilities = Abilities(device: "Test iPhone")
        abilities.register(.screen) { screen }

        let shown = try CaptureSource(kind: .phone, attachCarPlay: false).screen(on: device(abilities))

        #expect(shown as AnyObject === screen)
    }

    @Test func `should show a pinned panel's screen from the device's displays`() throws {
        let screen = MockScreen()
        let cover = MockDisplay()
        given(cover).screen().willReturn(screen)
        let displays = MockDisplays()
        given(displays).panel(.value(.secondary)).willReturn(cover)
        var abilities = Abilities(device: "iPhone Duo")
        abilities.register(.displays) { displays }

        let source = CaptureSource(kind: .phone, attachCarPlay: false, panel: .secondary)
        let shown = try source.screen(on: device(abilities))

        #expect(shown as AnyObject === screen)
    }

    @Test func `should enable CarPlay before showing its screen when the source says so`() throws {
        let screen = MockScreen()
        let carPlay = MockDisplay()
        given(carPlay).resolve().willReturn(DisplayBinding(
            kind: .carPlay, connectedScreenId: 2,
            portName: "com.apple.framebuffer.display", size: Size(width: 800, height: 480)))
        given(carPlay).screen().willReturn(screen)
        let carPlayRole = MockCarPlay()
        given(carPlayRole).display.willReturn(carPlay)
        given(carPlayRole).attach().willReturn()
        given(carPlayRole).settle().willReturn()
        var abilities = Abilities(device: "iPhone 17 Pro")
        abilities.register(.carPlay) { carPlayRole }

        let shown = try CaptureSource(kind: .carPlay, attachCarPlay: true).screen(on: device(abilities))

        #expect(shown as AnyObject === screen)
        verify(carPlayRole).attach().called(1)
    }

    /// A still of a car taken before its dashboard is up is black.
    @Test func `should let the car settle before showing its screen for a still`() throws {
        let carPlayRole = attachingCarPlay()
        var abilities = Abilities(device: "iPhone 17 Pro")
        abilities.register(.carPlay) { carPlayRole }

        _ = try CaptureSource(kind: .carPlay, attachCarPlay: true).screen(on: device(abilities))

        verify(carPlayRole).settle().called(1)
    }

    /// Gestures sent before the CarPlay session is up land nowhere.
    @Test func `should let the car settle before handing over its input`() throws {
        let carPlayRole = attachingCarPlay()
        var abilities = Abilities(device: "iPhone 17 Pro")
        abilities.register(.carPlay) { carPlayRole }

        _ = try CaptureSource(kind: .carPlay, attachCarPlay: true).input(on: device(abilities))

        verify(carPlayRole).settle().called(1)
    }

    /// A stream binds as soon as the car's screen is plugged in; the
    /// dashboard comes up on the live picture.
    @Test func `should not wait for the car to settle when binding a stream`() throws {
        let carPlayRole = attachingCarPlay()
        var abilities = Abilities(device: "iPhone 17 Pro")
        abilities.register(.carPlay) { carPlayRole }

        _ = try CaptureSource(kind: .carPlay, attachCarPlay: true).bind(to: device(abilities))

        verify(carPlayRole).settle().called(0)
    }

    private func attachingCarPlay() -> MockCarPlay {
        let carPlay = MockDisplay()
        given(carPlay).resolve().willReturn(DisplayBinding(
            kind: .carPlay, connectedScreenId: 2,
            portName: "com.apple.framebuffer.display", size: Size(width: 800, height: 480)))
        given(carPlay).screen().willReturn(MockScreen())
        given(carPlay).input().willReturn(InputMocks())
        let carPlayRole = MockCarPlay()
        given(carPlayRole).display.willReturn(carPlay)
        given(carPlayRole).attach().willReturn()
        given(carPlayRole).settle().willReturn()
        return carPlayRole
    }

    @Test func `should refuse the CarPlay plane on a device that has no CarPlay`() {
        let phone = device(Abilities(device: "Test iPhone"))

        #expect(throws: DeviceError.unable(ability: "carPlay", device: "Test iPhone")) {
            try CaptureSource(kind: .carPlay, attachCarPlay: false).screen(on: phone)
        }
    }

    @Test func `should touch a device's own screen when the source is the phone plane`() throws {
        let touch = MockTouch()
        var abilities = Abilities(device: "iPhone 17 Pro")
        abilities.register(.touch) { touch }

        let touched = try CaptureSource(kind: .phone, attachCarPlay: false).input(on: device(abilities))

        #expect(try touched.require(.touch) as AnyObject === touch)
    }

    @Test func `should refuse to touch a phone that registered no touch`() {
        var abilities = Abilities(device: "Test iPhone")
        abilities.register(.screen) { MockScreen() }

        #expect(throws: DeviceError.unable(ability: "touch", device: "Test iPhone")) {
            try CaptureSource(kind: .phone, attachCarPlay: false).input(on: device(abilities))
        }
    }

    private func device(_ abilities: Abilities) -> MockDevice {
        let device = MockDevice()
        given(device).name.willReturn("device")
        given(device).state.willReturn(.ready)
        given(device).abilities.willReturn(abilities)
        return device
    }
}
