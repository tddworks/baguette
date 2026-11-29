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
        let plan = try StreamDisplayPlan.from(
            cliFlag: command.display, requireExistingDisplay: command.requireExistingDisplay)
        #expect(plan.kind == .carPlay)
        #expect(!plan.attachCarPlay)
    }

    @Test func `should accept only a single 1 for the existing-display query and keep CarPlay attachment by default`() throws {
        #expect(try !StreamDisplayPlan.requireExistingDisplay(query: []))
        #expect(try StreamDisplayPlan.requireExistingDisplay(query: ["1"]))
        #expect(throws: (any Error).self) { try StreamDisplayPlan.requireExistingDisplay(query: ["true"]) }
        #expect(throws: (any Error).self) { try StreamDisplayPlan.requireExistingDisplay(query: ["1", "1"]) }
        #expect(StreamDisplayPlan.from(query: "carplay", requireExistingDisplay: true).attachCarPlay == false)
        #expect(StreamDisplayPlan.from(query: "carplay").attachCarPlay == true)
    }

    @Test func `should fail without attaching a car or substituting the phone when a required CarPlay screen is absent`() throws {
        let sim = MockSimulator()
        let carPlayRole = MockCarPlay()
        let display = MockDisplay()
        given(sim).carPlay().willReturn(carPlayRole)
        given(carPlayRole).display.willReturn(display)
        given(display).resolve().willThrow(FramebufferSelectionError.noMatchingFramebuffer(.carPlay))
        let plan = try StreamDisplayPlan.from(cliFlag: "carplay", requireExistingDisplay: true)
        #expect(throws: FramebufferSelectionError.noMatchingFramebuffer(.carPlay)) { try plan.bind(to: sim) }
        verify(carPlayRole).attach().called(0)
        verify(display).screen().called(0)
        verify(display).input().called(0)
        verify(sim).screen().called(0)
        verify(sim).input().called(0)
    }
}
