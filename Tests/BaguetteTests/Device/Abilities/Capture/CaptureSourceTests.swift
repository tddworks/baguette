import Testing
import Foundation
import Mockable
@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// A stream session binds to a display kind from the `display` query
/// (`phone`|`carplay`, default phone). A CarPlay source asks to attach the
/// car first; a phone source does not.
@Suite("CaptureSource")
struct CaptureSourceTests {

    @Test func `should stream the phone without enabling CarPlay when the display query is absent or empty`() {
        #expect(CaptureSource.from(query: nil) == CaptureSource(
            kind: .phone, attachCarPlay: false
        ))
        #expect(CaptureSource.from(query: "") == CaptureSource(
            kind: .phone, attachCarPlay: false
        ))
    }

    @Test func `should stream the phone without enabling CarPlay when the display query is phone`() {
        #expect(CaptureSource.from(query: "phone") == CaptureSource(
            kind: .phone, attachCarPlay: false
        ))
        #expect(CaptureSource.from(query: "PHONE") == CaptureSource(
            kind: .phone, attachCarPlay: false
        ))
    }

    @Test func `should stream CarPlay and enable its panel when the display query is carplay`() {
        #expect(CaptureSource.from(query: "carplay") == CaptureSource(
            kind: .carPlay, attachCarPlay: true
        ))
        #expect(CaptureSource.from(query: "CarPlay") == CaptureSource(
            kind: .carPlay, attachCarPlay: true
        ))
    }

    @Test func `should fall back to the phone without enabling CarPlay when the display query is unknown`() {
        #expect(CaptureSource.from(query: "tv") == CaptureSource(
            kind: .phone, attachCarPlay: false
        ))
    }

    @Test func `should show the phone on a model of a device`() throws {
        let model = try DeviceModelDefinition.parsing(json: DeviceModelDefinitionTests.macBook)
        #expect(CaptureSource.of(model) == CaptureSource(kind: .phone, attachCarPlay: false))
    }

    @Test func `should show CarPlay as the car has it when the model shows CarPlay`() throws {
        let json = DeviceModelDefinitionTests.macBookJSON.replacingOccurrences(
            of: #""usesScreenOverlay": false"#,
            with: #""usesScreenOverlay": false, "carScreen": {"physicalWidthMm": 125, "safeInset": 44}"#
        )
        let model = try DeviceModelDefinition.parsing(json: Data(json.utf8))
        let source = CaptureSource.of(model)
        #expect(source == CaptureSource(kind: .carPlay, attachCarPlay: true))
    }
}

/// Opening a stream on a source enables CarPlay when asked, then takes
/// screen and input from that display only — on a simulator as the
/// simulator family plays it (`SimulatorDevice`).
@Suite("CaptureSource.bind")
struct CaptureSourceBindTests {

    /// The simulator as a device: the family's own adapter over the mock.
    private func device(_ sim: MockSimulator) -> SimulatorDevice {
        given(sim).name.willReturn("iPhone 17 Pro")
        given(sim).runtime.willReturn("iOS 26.4")
        given(sim).state.willReturn(.booted)
        return SimulatorDevice(sim)
    }

    /// The touch role a bound input carries, as the object that plays it.
    private func touch(_ input: Abilities?) throws -> AnyObject {
        try #require(input).require(.touch) as AnyObject
    }

    @Test func `should bind the phone screen and input without touching CarPlay`() throws {
        let sim = MockSimulator()
        let screen = MockScreen()
        let input = InputMocks()
        given(sim).screen().willReturn(screen)
        given(sim).input().willReturn(input)

        let bound = try CaptureSource(kind: .phone, attachCarPlay: false).bind(to: device(sim))

        #expect(bound.screen as? MockScreen === screen)
        #expect(try touch(bound.input) === input)
        verify(sim).carPlay().called(0)
        verify(sim).displays().called(0)
    }

    /// A foldable's page brings the other panel in while the hinge is
    /// still turning — before the runtime has swapped — so the stream
    /// it opens must be pinned to that panel rather than follow the
    /// hinge. Pinned, the phone plane comes from `displays().panel(_:)`.
    @Test func `should bind the phone screen and input to the pinned panel`() throws {
        let sim = MockSimulator()
        let displays = MockDisplays()
        let display = MockDisplay()
        let screen = MockScreen()
        let input = InputMocks()
        given(sim).displays().willReturn(displays)
        given(displays).panel(.value(.secondary)).willReturn(display)
        given(display).screen().willReturn(screen)
        given(display).input().willReturn(input)

        let source = CaptureSource.from(query: nil, panel: "secondary")
        #expect(source.panel == .secondary)
        let bound = try source.bind(to: device(sim))

        #expect(bound.screen as? MockScreen === screen)
        #expect(try touch(bound.input) === input)
        verify(sim).screen().called(0)
    }

    @Test func `should leave the panel to the hinge when the panel query is absent, unknown or on CarPlay`() {
        #expect(CaptureSource.from(query: nil, panel: nil).panel == nil)
        #expect(CaptureSource.from(query: nil, panel: "inner").panel == nil)
        #expect(CaptureSource.from(query: "phone", panel: "primary").panel == .primary)
        // A pin only makes sense for the phone plane.
        #expect(CaptureSource.from(query: "carplay", panel: "secondary").panel == nil)
    }

    @Test func `should attach a car then bind its screen and input`() throws {
        let sim = MockSimulator()
        let carPlayRole = MockCarPlay()
        let carPlay = MockDisplay()
        let screen = MockScreen()
        let input = InputMocks()
        let binding = DisplayBinding(
            kind: .carPlay,
            connectedScreenId: 2,
            portName: "com.apple.framebuffer.display",
            size: Size(width: 800, height: 480)
        )
        given(sim).carPlay().willReturn(carPlayRole)
        given(carPlayRole).attach().willReturn(())
        given(carPlayRole).display.willReturn(carPlay)
        given(carPlay).resolve().willReturn(binding)
        given(carPlay).screen().willReturn(screen)
        given(carPlay).input().willReturn(input)

        let bound = try CaptureSource(kind: .carPlay, attachCarPlay: true).bind(to: device(sim))

        #expect(bound.screen as? MockScreen === screen)
        #expect(try touch(bound.input) === input)
        verify(carPlayRole).attach().called(1)
        verify(carPlay).resolve().called(1)
        verify(sim).screen().called(0)
        verify(sim).input().called(0)
    }

    @Test func `should fail closed when the CarPlay screen cannot be found`() {
        let sim = MockSimulator()
        let carPlayRole = MockCarPlay()
        let carPlay = MockDisplay()
        given(sim).carPlay().willReturn(carPlayRole)
        given(carPlayRole).attach().willReturn(())
        given(carPlayRole).display.willReturn(carPlay)
        given(carPlay).resolve().willThrow(FramebufferSelectionError.noMatchingFramebuffer(.carPlay))

        #expect(throws: FramebufferSelectionError.noMatchingFramebuffer(.carPlay)) {
            try CaptureSource(kind: .carPlay, attachCarPlay: true).bind(to: device(sim))
        }
        verify(carPlay).screen().called(0)
        verify(carPlay).input().called(0)
    }

    @Test func `should surface the failure when a car can't be attached`() {
        let sim = MockSimulator()
        let carPlayRole = MockCarPlay()
        given(sim).carPlay().willReturn(carPlayRole)
        given(carPlayRole).attach().willThrow(CarPlayEnableError.panelUnavailable)

        #expect(throws: CarPlayEnableError.panelUnavailable) {
            try CaptureSource(kind: .carPlay, attachCarPlay: true).bind(to: device(sim))
        }
        verify(sim).displays().called(0)
    }
}

/// CLI flags are strict where the WS query is forgiving: a typo'd
/// `--display carply` must fail the invocation, never silently capture
/// or touch the phone plane instead.
@Suite("CaptureSource.fromCLI")
struct CaptureSourceFromCLITests {

    @Test func `should stream the phone without enabling CarPlay when --display is absent`() throws {
        #expect(try CaptureSource.from(cliFlag: nil) == CaptureSource(
            kind: .phone, attachCarPlay: false
        ))
    }

    @Test func `should stream the phone without enabling CarPlay when --display is phone`() throws {
        #expect(try CaptureSource.from(cliFlag: "phone") == CaptureSource(
            kind: .phone, attachCarPlay: false
        ))
    }

    @Test func `should stream CarPlay and enable its panel when --display is carplay`() throws {
        #expect(try CaptureSource.from(cliFlag: "carplay") == CaptureSource(
            kind: .carPlay, attachCarPlay: true
        ))
        #expect(try CaptureSource.from(cliFlag: "CARPLAY") == CaptureSource(
            kind: .carPlay, attachCarPlay: true
        ))
    }

    @Test func `should reject an unknown --display value rather than fall back to the phone`() {
        #expect(throws: DisplayFlagError.unknown("carply")) {
            try CaptureSource.from(cliFlag: "carply")
        }
    }

    /// `--display ""` is the shape an unset variable takes —
    /// `--display "$PLANE"` with nothing in `$PLANE`. Reading it as phone
    /// is the silent-wrong-plane the strict parser exists to prevent, and
    /// it is the worst kind of silent: a CarPlay run against the phone
    /// passes, for the wrong reason. Omitting the flag entirely is how you
    /// ask for the default; passing it empty is a broken command line.
    @Test func `should reject an empty --display value rather than read it as phone`() {
        #expect(throws: DisplayFlagError.unknown("")) {
            try CaptureSource.from(cliFlag: "")
        }
    }

    /// The forgiving half of the pair is unchanged: a URL is not a command
    /// line, and `?display=` there still means phone.
    @Test func `should still read an empty display query as phone`() {
        #expect(CaptureSource.from(query: "") == CaptureSource(
            kind: .phone, attachCarPlay: false
        ))
    }

    /// The rejection is what the operator actually reads, so the wording is
    /// part of the contract: it has to name the planes that would have
    /// worked and echo the token that didn't, or a typo costs a round trip
    /// to the docs to spot.
    @Test func `should name both displays and echo what was typed when --display is rejected`() {
        #expect(
            DisplayFlagError.unknown("carply").message
            == #"--display must be one of: phone, carplay (got "carply")"#
        )
    }

    @Test func `should echo a blank --display value verbatim when it is rejected`() {
        #expect(
            DisplayFlagError.unknown(" ").message
            == #"--display must be one of: phone, carplay (got " ")"#
        )
    }
}

/// Domain error for host panel enablement failures — tests need a
/// concrete Error; Infra will map AppleScript failures onto this later.
enum CarPlayEnableError: Error, Equatable {
    case panelUnavailable
}
