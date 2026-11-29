import CoreGraphics
import Foundation
import Mockable
import Testing
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// A phone's CarPlay: Apple's CarPlay Simulator is the car. Attaching opens
/// it, waits for its window for this phone and connects the car's CarPlay
/// session with the car's own connect button.
@Suite("PhoneCarPlay")
struct PhoneCarPlayTests {

    private let carWindow = HostWindow(
        number: 6758, owner: "CarPlay Simulator", title: "CarPlay Simulator - Test iPhone",
        frame: CGRect(x: 2543, y: 845, width: 760, height: 708))
    private let otherPhone = HostWindow(
        number: 7000, owner: "CarPlay Simulator", title: "CarPlay Simulator - Work iPhone",
        frame: CGRect(x: 0, y: 0, width: 760, height: 708))

    /// CarPlay Simulator, not running yet unless said so; its car's session
    /// connects when pressed, unless the phone never answers.
    private func carPlaySimulator(
        running: Bool = false, session: CarPlaySession = .connected, phoneAnswers: Bool = true,
        presses: Presses = Presses()
    ) -> MockCarPlaySimulator {
        let simulator = MockCarPlaySimulator()
        let state = Running(running)
        let current = SessionState(session)
        given(simulator).isRunning.willProduce { state.value }
        given(simulator).quit().willProduce { state.value = false }
        given(simulator).open().willProduce { state.value = true }
        given(simulator).session(of: .any).willProduce { _ in current.value }
        given(simulator).connect(.any).willProduce { _ in
            presses.count += 1
            current.value = phoneAnswers ? .connected : .disconnected
        }
        return simulator
    }

    private func carPlay(_ simulator: MockCarPlaySimulator) -> PhoneCarPlay {
        PhoneCarPlay(phone: "Test iPhone", simulator: simulator, display: MockDisplay(), pause: { _ in })
    }

    @Test func `should see a car attached while CarPlay Simulator shows the phone's car`() {
        let simulator = carPlaySimulator()
        given(simulator).windows().willReturn([carWindow])

        #expect(carPlay(simulator).isAttached)
    }

    @Test func `should see no car attached when CarPlay Simulator shows another phone's car`() {
        let simulator = carPlaySimulator()
        given(simulator).windows().willReturn([otherPhone])

        #expect(!carPlay(simulator).isAttached)
    }

    @Test func `should leave CarPlay Simulator alone when attaching and the phone's car is there`() throws {
        let simulator = carPlaySimulator()
        given(simulator).windows().willReturn([carWindow])

        try carPlay(simulator).attach()

        verify(simulator).open().called(0)
    }

    @Test func `should open CarPlay Simulator and wait for the phone's car when attaching`() throws {
        let simulator = carPlaySimulator()
        let shown = ShownAfter(3)
        given(simulator).windows().willProduce { shown.tick() ? [self.carWindow] : [] }

        try carPlay(simulator).attach()

        verify(simulator).open().called(1)
    }

    /// Running without the phone's car, CarPlay Simulator doesn't bring one
    /// back when opened again; a fresh launch connects to the phone.
    @Test func `should relaunch CarPlay Simulator when it runs without the phone's car`() throws {
        let simulator = carPlaySimulator(running: true)
        let shown = ShownAfter(2)
        given(simulator).windows().willProduce { shown.tick() ? [self.carWindow] : [] }

        try carPlay(simulator).attach()

        verify(simulator).quit().called(1)
        verify(simulator).open().called(1)
    }

    @Test func `should launch CarPlay Simulator without quitting when it isn't running`() throws {
        let simulator = carPlaySimulator(running: false)
        let shown = ShownAfter(2)
        given(simulator).windows().willProduce { shown.tick() ? [self.carWindow] : [] }

        try carPlay(simulator).attach()

        verify(simulator).quit().called(0)
        verify(simulator).open().called(1)
    }

    @Test func `should say the phone has no car when CarPlay Simulator never shows it`() {
        let simulator = carPlaySimulator()
        given(simulator).windows().willReturn([otherPhone])

        #expect(throws: PhoneCarPlayError.noCar(phone: "Test iPhone")) { try carPlay(simulator).attach() }
    }

    @Test func `should see no car attached while the car's CarPlay session is disconnected`() {
        let simulator = carPlaySimulator(session: .disconnected)
        given(simulator).windows().willReturn([carWindow])

        #expect(!carPlay(simulator).isAttached)
    }

    /// The car's own connect button starts CarPlay on the phone — no pointer,
    /// no tap inside CarPlay.
    @Test func `should connect the car's CarPlay session when attaching a car that is disconnected`() throws {
        let presses = Presses()
        let simulator = carPlaySimulator(session: .disconnected, presses: presses)
        given(simulator).windows().willReturn([carWindow])

        try carPlay(simulator).attach()

        #expect(presses.count == 1)
        verify(simulator).open().called(0)
    }

    @Test func `should leave a connected session alone when attaching`() throws {
        let presses = Presses()
        let simulator = carPlaySimulator(session: .connected, presses: presses)
        given(simulator).windows().willReturn([carWindow])

        try carPlay(simulator).attach()

        #expect(presses.count == 0)
    }

    /// A locked phone lets the session go Connecting, then back.
    @Test func `should say the phone didn't connect when the car's session never connects`() {
        let simulator = carPlaySimulator(session: .disconnected, phoneAnswers: false)
        given(simulator).windows().willReturn([carWindow])

        #expect(throws: PhoneCarPlayError.notConnected(phone: "Test iPhone")) { try carPlay(simulator).attach() }
    }

    @Test func `should relaunch CarPlay Simulator when reattaching even with the phone's car there`() throws {
        let simulator = carPlaySimulator(running: true)
        given(simulator).windows().willReturn([carWindow])

        try carPlay(simulator).reattach()

        verify(simulator).quit().called(1)
        verify(simulator).open().called(1)
    }
}

/// Answers false for the first `n` checks, then true.
private final class ShownAfter: @unchecked Sendable {
    private var left: Int
    init(_ n: Int) { left = n }
    func tick() -> Bool {
        if left == 0 { return true }
        left -= 1
        return false
    }
}

private final class Running: @unchecked Sendable {
    var value: Bool
    init(_ value: Bool) { self.value = value }
}

private final class SessionState: @unchecked Sendable {
    var value: CarPlaySession
    init(_ value: CarPlaySession) { self.value = value }
}

final class Presses: @unchecked Sendable {
    var count = 0
}
