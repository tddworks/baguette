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
    private func recording(
        _ steps: Steps, supportsSession: Bool = true, dashboardStartsAfter checks: Int = 0
    ) -> MockCarConnection {
        let launch = Countdown(checks)
        let connection = MockCarConnection()
        given(connection).supportsSession.willReturn(supportsSession)
        given(connection).screens().willReturn(screens)
        given(connection).describe(.any).willProduce { steps.add("describe \($0.screenId)") }
        given(connection).buildDigitizer().willProduce { steps.add("digitizer") }
        given(connection).power(.any, on: .any).willProduce { car, on in steps.add("power \(car.screenId) \(on ? "on" : "off")") }
        given(connection).startSession().willProduce { steps.add("session on") }
        given(connection).withdrawDescription(.any).willProduce { steps.add("withdraw \($0.screenId)") }
        given(connection).isDashboardShowing().willProduce {
            let running = launch.tick()
            steps.add(running ? "dashboard showing" : "dashboard not yet")
            return running
        }
        given(connection).patchDashboard().willProduce { steps.add("patch") }
        return connection
    }

    /// Starting the session launches the CarPlay app, which dies at once
    /// unpatched — and macOS shows a crash dialog for every death.
    /// Nothing is ever killed: restarting a CarPlay app that is waiting on
    /// carkitd ends in a SIGKILL, which macOS reports as a crash dialog. The
    /// description goes once the session has read it: a carkitd that starts
    /// while it exists — at the next boot — loops at full CPU once a car is
    /// attached.
    @Test func `should plug in a described and patched car, start the session, then withdraw the description`() throws {
        let steps = Steps()
        let attachment = CarPlayAttachment(
            connection: recording(steps), fallback: MockExternalDisplayPanel(), pause: { _ in })

        try attachment.enableCarPlay()

        #expect(steps.all == [
            "describe 2", "digitizer", "patch", "power 2 off", "power 2 on", "session on", "dashboard showing", "withdraw 2",
        ])
    }

    /// The dashboard takes a moment to draw its first frame; a screenshot
    /// taken the instant attaching returns is black.
    /// carkitd builds the session from the description seconds after the
    /// session starts; withdrawn before the dashboard shows — even once the
    /// CarPlay app's process is up — the car stays black.
    @Test func `should keep the description until the CarPlay dashboard is showing`() throws {
        let steps = Steps()
        let attachment = CarPlayAttachment(
            connection: recording(steps, dashboardStartsAfter: 2), fallback: MockExternalDisplayPanel(),
            pause: { _ in })

        try attachment.enableCarPlay()

        #expect(Array(steps.all.drop { $0 != "session on" }) == [
            "session on", "dashboard not yet", "dashboard not yet", "dashboard showing", "withdraw 2",
        ])
    }

    /// Never waits forever: a dashboard that never shows still mustn't leave
    /// the description behind for the next boot.
    @Test func `should withdraw the description even when the dashboard never shows`() throws {
        let steps = Steps()
        let attachment = CarPlayAttachment(
            connection: recording(steps, dashboardStartsAfter: 1_000), fallback: MockExternalDisplayPanel(),
            pause: { _ in })

        try attachment.enableCarPlay()

        #expect(steps.all.filter { $0 == "dashboard not yet" }.count == 20)
        #expect(steps.all.last == "withdraw 2")
    }

    @Test func `should give the dashboard time to draw before the car counts as attached`() throws {
        let steps = Steps()
        let attachment = CarPlayAttachment(
            connection: recording(steps), fallback: MockExternalDisplayPanel(),
            pause: { steps.add("pause \($0)") })

        try attachment.enableCarPlay()

        #expect(steps.all.suffix(2) == ["withdraw 2", "pause 3.0"])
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
            "describe 2", "digitizer", "patch", "power 2 off", "power 2 on", "session on", "dashboard showing", "withdraw 2",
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

    private func probing(powered: Bool) -> CarPlayAttachment {
        let connection = MockCarConnection()
        given(connection).supportsSession.willReturn(true)
        given(connection).screens().willReturn(screens)
        given(connection).isPowered(.value(car)).willReturn(powered)
        return CarPlayAttachment(connection: connection, fallback: MockExternalDisplayPanel(), pause: { _ in })
    }

    /// Nothing but baguette powers TVOut, and the description is withdrawn
    /// once read, so a powered TVOut is the attached car.
    @Test func `should report CarPlay while the car's screen is plugged in`() {
        #expect(probing(powered: true).hasCarPlay)
    }

    @Test func `should report no CarPlay when the car is not plugged in`() {
        #expect(!probing(powered: false).hasCarPlay)
    }

    @Test func `should report CarPlay as the Simulator menu sees it when this CoreSimulator cannot start a session`() {
        let fallback = MockExternalDisplayPanel()
        given(fallback).hasCarPlay.willReturn(true)
        let attachment = CarPlayAttachment(
            connection: recording(Steps(), supportsSession: false), fallback: fallback, pause: { _ in })

        #expect(attachment.hasCarPlay)
    }
}

/// Answers false for the first `n` checks, then true.
private final class Countdown: @unchecked Sendable {
    private var left: Int
    init(_ n: Int) { left = n }
    func tick() -> Bool {
        if left == 0 { return true }
        left -= 1
        return false
    }
}

private final class Steps: @unchecked Sendable {
    private let lock = NSLock()
    private var steps: [String] = []
    func add(_ step: String) { lock.withLock { steps.append(step) } }
    var all: [String] { lock.withLock { steps } }
}
