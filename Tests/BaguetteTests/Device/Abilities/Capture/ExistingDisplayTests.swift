import ArgumentParser
import Mockable
import Testing

@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

@Suite("ExistingDisplay")
struct ExistingDisplayTests {
    @Test func `should not attach CarPlay implicitly when input asks for --require-existing-display`() throws {
        let command = try InputCommand.parse(["--udid", "SIM", "--display", "carplay", "--require-existing-display"])
        #expect(command.requireExistingDisplay)
        let source = try CaptureSource.from(
            cliFlag: command.display, requireExistingDisplay: command.requireExistingDisplay)
        #expect(source.kind == .carPlay)
        #expect(!source.attachCarPlay)
    }

    @Test func `should accept only a single 1 for the existing-display query and keep CarPlay attachment by default`() throws {
        #expect(try !CaptureSource.requireExistingDisplay(query: []))
        #expect(try CaptureSource.requireExistingDisplay(query: ["1"]))
        #expect(throws: (any Error).self) { try CaptureSource.requireExistingDisplay(query: ["true"]) }
        #expect(throws: (any Error).self) { try CaptureSource.requireExistingDisplay(query: ["1", "1"]) }
        #expect(CaptureSource.from(query: "carplay", requireExistingDisplay: true).attachCarPlay == false)
        #expect(CaptureSource.from(query: "carplay").attachCarPlay == true)
    }

    @Test func `should fail without attaching a car or substituting the phone when a required CarPlay screen is absent`() throws {
        let sim = MockSimulator()
        let carPlayRole = MockCarPlay()
        let display = MockDisplay()
        given(sim).name.willReturn("iPhone 17 Pro")
        given(sim).runtime.willReturn("iOS 26.4")
        given(sim).state.willReturn(.booted)
        given(sim).carPlay().willReturn(carPlayRole)
        given(carPlayRole).display.willReturn(display)
        given(display).resolve().willThrow(FramebufferSelectionError.noMatchingFramebuffer(.carPlay))
        let source = try CaptureSource.from(cliFlag: "carplay", requireExistingDisplay: true)
        #expect(throws: FramebufferSelectionError.noMatchingFramebuffer(.carPlay)) { try source.bind(to: SimulatorDevice(sim)) }
        verify(carPlayRole).attach().called(0)
        verify(display).screen().called(0)
        verify(display).input().called(0)
        verify(sim).screen().called(0)
        verify(sim).input().called(0)
    }
}
