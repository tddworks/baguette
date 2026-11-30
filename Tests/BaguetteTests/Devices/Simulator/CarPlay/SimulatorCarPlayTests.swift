import Testing
import Foundation
import Mockable
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// A simulator's CarPlay: attach a car only when none is attached, attach
/// afresh when asked whatever is there, and show the car on its display.
@Suite("SimulatorCarPlay")
struct SimulatorCarPlayTests {

    private func carPlay(_ attachment: MockCarAttachment, display: any Display = MockDisplay()) -> SimulatorCarPlay {
        SimulatorCarPlay(attachment: attachment, display: display)
    }

    /// A one-shot caller — a still, a gesture script — goes on only once the
    /// car it attached has its session and its dashboard.
    @Test func `should wait for the car to settle when asked`() {
        let attachment = MockCarAttachment()
        given(attachment).settle().willReturn()

        carPlay(attachment).settle()

        verify(attachment).settle().called(1)
    }

    @Test func `should leave the car alone when attaching and a car is already attached`() throws {
        let attachment = MockCarAttachment()
        given(attachment).hasCar.willReturn(true)
        given(attachment).attach().willReturn()
        let carPlay = carPlay(attachment)

        #expect(carPlay.isAttached)
        try carPlay.attach()
        verify(attachment).attach().called(0)
    }

    @Test func `should attach once and report the car attached when attaching`() throws {
        let attachment = MockCarAttachment()
        let state = AttachedState()
        given(attachment).hasCar.willProduce { state.attached }
        given(attachment).attach().willProduce { state.attached = true }
        let carPlay = carPlay(attachment)

        #expect(!carPlay.isAttached)
        try carPlay.attach()
        #expect(carPlay.isAttached)
        try carPlay.attach()
        verify(attachment).attach().called(1)
    }

    @Test func `should report the car attached after attaching when the attachment still can't tell`() throws {
        let attachment = MockCarAttachment()
        given(attachment).hasCar.willReturn(false)
        given(attachment).attach().willReturn()
        let carPlay = carPlay(attachment)

        try carPlay.attach()
        #expect(carPlay.isAttached)
        try carPlay.attach()
        verify(attachment).attach().called(1)
    }

    /// Attaching is guarded, and rightly so — plugging a car in again would
    /// disturb one that works. Reattaching is the opposite request: the
    /// caller has seen what's there and it is no good, so it must not
    /// consult the guard.
    @Test func `should attach the car afresh when reattaching even if one is attached`() throws {
        let attachment = MockCarAttachment()
        given(attachment).hasCar.willReturn(true)
        given(attachment).reattach().willReturn()
        let carPlay = carPlay(attachment)

        try carPlay.reattach()

        verify(attachment).reattach().called(1)
        verify(attachment).attach().called(0)
    }

    @Test func `should show CarPlay on the car's display`() {
        let display = MockDisplay()
        let carPlay = carPlay(MockCarAttachment(), display: display)

        #expect(carPlay.display as? MockDisplay === display)
    }

    private final class AttachedState: @unchecked Sendable {
        var attached = false
    }
}
