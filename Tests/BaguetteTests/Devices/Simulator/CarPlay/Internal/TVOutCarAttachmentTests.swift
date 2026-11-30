import Foundation
import Mockable
import Testing
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// Attaching a CarPlay car to a simulator without Simulator.app: the car is
/// described and the guest patched before TVOut is plugged in, and the
/// session starts once the car display exists.
@Suite("TVOutCarAttachment")
struct CarPlayAttachmentTests {

    private let car = TVOutCar(screenId: 2, size: Size(width: 720, height: 480))
    private let screens = [
        ConnectedScreenRecord(screenId: 1, name: "LCD", screenType: .integrated, size: Size(width: 1320, height: 2868)),
        ConnectedScreenRecord(screenId: 2, name: "TVOut", screenType: .tvOut, size: Size(width: 720, height: 480)),
    ]

    /// A connection that writes each step it is asked for into `steps`.
    private func recording(
        _ steps: Steps, supportsSession: Bool = true, dashboardStartsAfter checks: Int = 0,
        plugged: Bool = false
    ) -> MockCarConnection {
        let launch = Countdown(checks)
        let connection = MockCarConnection()
        given(connection).supportsSession.willReturn(supportsSession)
        given(connection).screens().willReturn(screens)
        given(connection).isPowered(.any).willReturn(plugged)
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

    /// An attachment whose settling — session, dashboard, withdrawal — runs
    /// at once, inline, so a test reads every step in order.
    private func inline(_ connection: MockCarConnection, pause: @escaping @Sendable (TimeInterval) -> Void = { _ in })
        -> TVOutCarAttachment
    {
        TVOutCarAttachment(connection: connection, fallback: MockCarAttachment(), pause: pause, later: { $0() })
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

        try inline(recording(steps)).attach()

        #expect(steps.all == [
            "describe 2", "digitizer", "patch", "power 2 on", "session on", "dashboard showing", "withdraw 2",
        ])
    }

    /// The session needs only the patch armed, not the car display —
    /// started the instant the screen is plugged in, CarPlay comes up as it
    /// does a second later. Started before the attach returns, it survives
    /// a process that exits or dies straight after.
    @Test func `should start the CarPlay session before handing the car over`() throws {
        let steps = Steps()
        let attachment = TVOutCarAttachment(
            connection: recording(steps), fallback: MockCarAttachment(),
            pause: { steps.add("pause \($0)") }, later: Later().hold)

        try attachment.attach()

        #expect(steps.all == ["describe 2", "digitizer", "patch", "power 2 on", "session on"])
    }

    /// A screen left plugged in with no dashboard is an attach that never
    /// finished, or one still coming up: starting the session again is
    /// harmless, while unplugging would set a coming dashboard back.
    @Test func `should finish a car left plugged in without unplugging it`() throws {
        let steps = Steps()

        try inline(recording(steps, plugged: true)).attach()

        #expect(!steps.all.contains("power 2 off"))
        #expect(!steps.all.contains("power 2 on"))
        #expect(steps.all.contains("session on"))
    }

    /// The car's screen streams from the moment it is plugged in: the
    /// session, the dashboard's few seconds and the withdrawal follow on
    /// the live picture, as they do in Simulator.app — nothing waits on
    /// them before the stream binds.
    @Test func `should hand the car over once its screen is plugged in, before the dashboard is up`() throws {
        let steps = Steps()
        let settling = Later()
        let attachment = TVOutCarAttachment(
            connection: recording(steps), fallback: MockCarAttachment(),
            pause: { steps.add("pause \($0)") }, later: settling.hold)

        try attachment.attach()
        #expect(!steps.all.contains("dashboard showing"))

        settling.run()
        #expect(Array(steps.all.drop { $0 != "session on" }.dropFirst()) == [
            "dashboard showing", "withdraw 2", "pause 3.0",
        ])
    }

    /// A screen that is off reads the description the moment it is
    /// switched on; a pulse off first only costs time.
    @Test func `should plug the car in without unplugging it first when its screen is off`() throws {
        let steps = Steps()

        try inline(recording(steps, plugged: false), pause: { steps.add("pause \($0)") }).attach()

        #expect(!steps.all.contains("power 2 off"))
        #expect(steps.all.contains("power 2 on"))
    }

    /// The description is read on the hotplug only, so a screen already on
    /// is unplugged and plugged in again.
    @Test func `should replug the car's screen when it is already plugged in`() throws {
        let steps = Steps()

        try inline(recording(steps, plugged: true), pause: { steps.add("pause \($0)") }).reattach()

        #expect(Array(steps.all.drop { $0 != "power 2 off" }.prefix(3)) == [
            "power 2 off", "pause 0.5", "power 2 on",
        ])
    }

    /// The dashboard takes a moment to draw its first frame; a screenshot
    /// taken the instant attaching returns is black.
    /// carkitd builds the session from the description seconds after the
    /// session starts; withdrawn before the dashboard shows — even once the
    /// CarPlay app's process is up — the car stays black.
    @Test func `should keep the description until the CarPlay dashboard is showing`() throws {
        let steps = Steps()
        try inline(recording(steps, dashboardStartsAfter: 2)).attach()

        #expect(Array(steps.all.drop { $0 != "session on" }) == [
            "session on", "dashboard not yet", "dashboard not yet", "dashboard showing", "withdraw 2",
        ])
    }

    /// Never waits forever: a dashboard that never shows still mustn't leave
    /// the description behind for the next boot.
    @Test func `should withdraw the description even when the dashboard never shows`() throws {
        let steps = Steps()
        try inline(recording(steps, dashboardStartsAfter: 1_000)).attach()

        #expect(steps.all.filter { $0 == "dashboard not yet" }.count == 20)
        #expect(steps.all.last == "withdraw 2")
    }

    /// The stream shows the dashboard's first frame when it comes; holding
    /// the attach back for it only kept the pane empty longer.
    @Test func `should not hold the car back for the dashboard's first frame`() throws {
        let steps = Steps()
        let attachment = TVOutCarAttachment(
            connection: recording(steps), fallback: MockCarAttachment(),
            pause: { steps.add("pause \($0)") }, later: Later().hold)

        try attachment.attach()

        #expect(!steps.all.contains { $0.hasPrefix("pause") })
    }

    /// A still or a scripted gesture wants the dashboard drawn, and a
    /// process that exits mustn't leave the description behind: the first
    /// frame lags the wallpaper app by a moment, and a shot sooner is black.
    @Test func `should give the dashboard time to draw before the car counts as settled`() throws {
        let steps = Steps()

        try inline(recording(steps), pause: { steps.add("pause \($0)") }).attach()

        #expect(steps.all.suffix(2) == ["withdraw 2", "pause 3.0"])
    }

    @Test func `should finish settling the car before a one-shot caller goes on`() throws {
        let steps = Steps()
        let attachment = TVOutCarAttachment(
            connection: recording(steps), fallback: MockCarAttachment(), pause: { steps.add("pause \($0)") })

        try attachment.attach()
        attachment.settle()

        #expect(steps.all.suffix(2) == ["withdraw 2", "pause 3.0"])
    }

    /// Asking the guest's bridge to end a session that isn't running
    /// poisons it: it then answers every request, even a start, with
    /// "CarPlayServices controller already inactive". Reattaching never
    /// ends the session — starting one that is on is harmless.
    @Test func `should reattach the car without ever ending the CarPlay session`() throws {
        let steps = Steps()
        try inline(recording(steps, plugged: true)).reattach()

        #expect(steps.all == [
            "describe 2", "digitizer", "patch", "power 2 off", "power 2 on", "session on", "dashboard showing", "withdraw 2",
        ])
    }


    @Test func `should refuse to attach a car when the device has no TVOut screen`() {
        let connection = MockCarConnection()
        given(connection).supportsSession.willReturn(true)
        given(connection).screens().willReturn([screens[0]])
        let attachment = TVOutCarAttachment(
            connection: connection, fallback: MockCarAttachment(), pause: { _ in })

        #expect(throws: TVOutCarAttachmentError.noCarScreen) { try attachment.attach() }
    }

    @Test func `should attach through the Simulator menu when this CoreSimulator cannot start a CarPlay session`() throws {
        let steps = Steps()
        let fallback = MockCarAttachment()
        given(fallback).attach().willReturn()
        given(fallback).reattach().willReturn()
        let attachment = TVOutCarAttachment(
            connection: recording(steps, supportsSession: false), fallback: fallback, pause: { _ in })

        given(fallback).settle().willReturn()
        try attachment.attach()
        try attachment.reattach()
        attachment.settle()

        #expect(steps.all.isEmpty)
        verify(fallback).attach().called(1)
        verify(fallback).reattach().called(1)
        verify(fallback).settle().called(1)
    }

    private func probing(powered: Bool, dashboard: Bool = true) -> TVOutCarAttachment {
        let connection = MockCarConnection()
        given(connection).supportsSession.willReturn(true)
        given(connection).screens().willReturn(screens)
        given(connection).isPowered(.value(car)).willReturn(powered)
        given(connection).isDashboardShowing().willReturn(dashboard)
        return TVOutCarAttachment(connection: connection, fallback: MockCarAttachment(), pause: { _ in })
    }

    @Test func `should report CarPlay while its dashboard shows on the plugged-in car`() {
        #expect(probing(powered: true, dashboard: true).hasCar)
    }

    /// A powered screen alone was taken for a car: an attach whose process
    /// died before the session started then counted as attached, was never
    /// finished, and streamed black.
    @Test func `should report no CarPlay when the car is plugged in but no dashboard shows`() {
        #expect(!probing(powered: true, dashboard: false).hasCar)
    }

    @Test func `should report no CarPlay when the car is not plugged in`() {
        #expect(!probing(powered: false).hasCar)
    }

    @Test func `should report CarPlay as the Simulator menu sees it when this CoreSimulator cannot start a session`() {
        let fallback = MockCarAttachment()
        given(fallback).hasCar.willReturn(true)
        let attachment = TVOutCarAttachment(
            connection: recording(Steps(), supportsSession: false), fallback: fallback, pause: { _ in })

        #expect(attachment.hasCar)
    }
}

/// Holds the settling work an attach hands off, until the test runs it.
private final class Later: @unchecked Sendable {
    private let lock = NSLock()
    private var work: [@Sendable () -> Void] = []
    var hold: @Sendable (@escaping @Sendable () -> Void) -> Void {
        { [self] next in lock.withLock { work.append(next) } }
    }
    func run() { for next in lock.withLock({ work }) { next() } }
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
