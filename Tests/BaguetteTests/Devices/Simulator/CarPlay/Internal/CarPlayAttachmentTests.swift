import Foundation
import Mockable
import Testing
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// Attaching a CarPlay car to a simulator without Simulator.app: the car is
/// described and the guest patched before TVOut is plugged in, and the
/// session starts once the car display exists.
@Suite("CarPlayAttachment")
struct CarPlayAttachmentTests {

    private let car = CarDisplay(screenId: 2, size: Size(width: 720, height: 480))
    private let screens = [
        ConnectedScreenRecord(screenId: 1, name: "LCD", screenType: .integrated, size: Size(width: 1320, height: 2868)),
        ConnectedScreenRecord(screenId: 2, name: "TVOut", screenType: .tvOut, size: Size(width: 720, height: 480)),
    ]

    /// A connection that writes each step it is asked for into `steps`.
    private func recording(_ steps: Steps, supportsSession: Bool = true) -> MockCarConnection {
        let connection = MockCarConnection()
        given(connection).supportsSession.willReturn(supportsSession)
        given(connection).screens().willReturn(screens)
        given(connection).describe(.any).willProduce { steps.add("describe \($0.screenId)") }
        given(connection).buildDigitizer().willProduce { steps.add("digitizer") }
        given(connection).power(.any, on: .any).willProduce { car, on in steps.add("power \(car.screenId) \(on ? "on" : "off")") }
        given(connection).startSession().willProduce { steps.add("session on") }
        given(connection).patchDashboard().willProduce { steps.add("patch") }
        return connection
    }

    /// Starting the session launches the CarPlay app, which dies at once
    /// unpatched — and macOS shows a crash dialog for every death.
    /// Nothing is ever killed: restarting a CarPlay app that is waiting on
    /// carkitd ends in a SIGKILL, which macOS reports as a crash dialog.
    @Test func `should plug in a described and patched car, then start the session`() throws {
        let steps = Steps()
        let attachment = CarPlayAttachment(
            connection: recording(steps), fallback: MockExternalDisplayPanel(), pause: { _ in })

        try attachment.enableCarPlay()

        #expect(steps.all == [
            "describe 2", "digitizer", "patch", "power 2 off", "power 2 on", "session on",
        ])
    }

    /// The dashboard takes a moment to draw its first frame; a screenshot
    /// taken the instant attaching returns is black.
    @Test func `should give the dashboard time to draw before the car counts as attached`() throws {
        let steps = Steps()
        let attachment = CarPlayAttachment(
            connection: recording(steps), fallback: MockExternalDisplayPanel(),
            pause: { steps.add("pause \($0)") })

        try attachment.enableCarPlay()

        #expect(steps.all.suffix(2) == ["session on", "pause 3.0"])
    }

    /// Asking the guest's bridge to end a session that isn't running
    /// poisons it: it then answers every request, even a start, with
    /// "CarPlayServices controller already inactive". Reattaching never
    /// ends the session — starting one that is on is harmless.
    @Test func `should reattach the car without ever ending the CarPlay session`() throws {
        let steps = Steps()
        let attachment = CarPlayAttachment(
            connection: recording(steps), fallback: MockExternalDisplayPanel(), pause: { _ in })

        try attachment.recoverCarPlay()

        #expect(steps.all == [
            "describe 2", "digitizer", "patch", "power 2 off", "power 2 on", "session on",
        ])
    }


    @Test func `should refuse to attach a car when the device has no TVOut screen`() {
        let connection = MockCarConnection()
        given(connection).supportsSession.willReturn(true)
        given(connection).screens().willReturn([screens[0]])
        let attachment = CarPlayAttachment(
            connection: connection, fallback: MockExternalDisplayPanel(), pause: { _ in })

        #expect(throws: CarPlayAttachmentError.noCarScreen) { try attachment.enableCarPlay() }
    }

    @Test func `should attach through the Simulator menu when this CoreSimulator cannot start a CarPlay session`() throws {
        let steps = Steps()
        let fallback = MockExternalDisplayPanel()
        given(fallback).enableCarPlay().willReturn()
        given(fallback).recoverCarPlay().willReturn()
        let attachment = CarPlayAttachment(
            connection: recording(steps, supportsSession: false), fallback: fallback, pause: { _ in })

        try attachment.enableCarPlay()
        try attachment.recoverCarPlay()

        #expect(steps.all.isEmpty)
        verify(fallback).enableCarPlay().called(1)
        verify(fallback).recoverCarPlay().called(1)
    }

    private func probing(described: Bool, powered: Bool) -> CarPlayAttachment {
        let connection = MockCarConnection()
        given(connection).supportsSession.willReturn(true)
        given(connection).screens().willReturn(screens)
        given(connection).isDescribed(.value(car)).willReturn(described)
        given(connection).isPowered(.value(car)).willReturn(powered)
        return CarPlayAttachment(connection: connection, fallback: MockExternalDisplayPanel(), pause: { _ in })
    }

    @Test func `should report CarPlay while the car is described and plugged in`() {
        #expect(probing(described: true, powered: true).hasCarPlay)
    }

    @Test func `should report no CarPlay when the car is not plugged in`() {
        #expect(!probing(described: true, powered: false).hasCarPlay)
    }

    /// A plain TV out the user switched on is powered but no car.
    @Test func `should report no CarPlay when TVOut is plugged in without a car description`() {
        #expect(!probing(described: false, powered: true).hasCarPlay)
    }

    @Test func `should report CarPlay as the Simulator menu sees it when this CoreSimulator cannot start a session`() {
        let fallback = MockExternalDisplayPanel()
        given(fallback).hasCarPlay.willReturn(true)
        let attachment = CarPlayAttachment(
            connection: recording(Steps(), supportsSession: false), fallback: fallback, pause: { _ in })

        #expect(attachment.hasCarPlay)
    }
}

private final class Steps: @unchecked Sendable {
    private let lock = NSLock()
    private var steps: [String] = []
    func add(_ step: String) { lock.withLock { steps.append(step) } }
    var all: [String] { lock.withLock { steps } }
}
