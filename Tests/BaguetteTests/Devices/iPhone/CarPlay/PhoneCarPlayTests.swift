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

    @Test func `should explain the screen recording requirement when macOS hides Apple's car`() {
        let simulator = carPlaySimulator(running: true, canCapture: false)
        let car = carPlay(simulator)
        #expect(throws: CarPlaySimulatorError.screenRecordingRequired) { try car.attach() }
        #expect(simulator.isRunning)
        #expect(throws: CarPlaySimulatorError.screenRecordingRequired) { try car.reattach() }
        #expect(simulator.isRunning)
    }

    @Test func `should disconnect only this phone's car when its receiver is changed`() throws {
        let simulator = MockCarPlaySimulator(), state = SessionState(.connected)
        given(simulator).windows().willProduce { state.value == .disconnected ? [] : [self.carWindow] }
        given(simulator).session(of: .any).willProduce { _ in state.value }
        given(simulator).disconnect(.any).willProduce { _ in state.value = .disconnected }
        let car = carPlay(simulator)
        try car.disconnect()
        #expect(!car.isAttached)
    }

    private let carWindow = HostWindow(
        number: 6758, owner: "CarPlay Simulator", title: "CarPlay Simulator - Test iPhone",
        frame: CGRect(x: 2543, y: 845, width: 760, height: 708))
    private let otherPhone = HostWindow(
        number: 7000, owner: "CarPlay Simulator", title: "CarPlay Simulator - Work iPhone",
        frame: CGRect(x: 0, y: 0, width: 760, height: 708))

    /// CarPlay Simulator, not running yet unless said so; its car's session
    /// connects when pressed, unless the phone never answers.
    private func carPlaySimulator(
        running: Bool = false, canCapture: Bool = true,
        session: CarPlaySession = .connected, phoneAnswers: Bool = true,
        presses: Presses = Presses(), launches: Presses = Presses()
    ) -> MockCarPlaySimulator {
        let simulator = MockCarPlaySimulator()
        given(simulator).canCapture.willReturn(canCapture)
        let state = Running(running)
        let current = SessionState(session)
        given(simulator).isRunning.willProduce { state.value }
        given(simulator).quit().willProduce { state.value = false }
        given(simulator).open().willProduce { state.value = true; launches.count += 1 }
        given(simulator).show(phone: .any).willReturn(true)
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

    /// An existing app restores this phone through Sessions.
    @Test func `should restore the phone's car when CarPlay Simulator is already running`() throws {
        let simulator = carPlaySimulator(running: true)
        let shown = ShownAfter(2)
        given(simulator).windows().willProduce { shown.tick() ? [self.carWindow] : [] }

        try carPlay(simulator).attach()

        verify(simulator).quit().called(0)
        verify(simulator).open().called(0)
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

    @Test func `should rebuild the selected car when switching back without disturbing another phone`() throws {
        let simulator = MockCarPlaySimulator(), state = CarWindows([carWindow, otherPhone])
        let reopened = HostWindow(number: 9000, owner: carWindow.owner, title: carWindow.title, frame: carWindow.frame)
        given(simulator).canCapture.willReturn(true)
        given(simulator).isRunning.willReturn(true)
        given(simulator).windows().willProduce { state.windows }
        given(simulator).session(of: .any).willProduce { _ in state.session }
        given(simulator).open().willProduce { state.launches += 1 }
        given(simulator).disconnect(.any).willProduce { car in
            state.windows.removeAll { $0.number == car.number }; state.session = .disconnected
        }
        given(simulator).show(phone: .value("Test iPhone")).willProduce { _ in
            state.windows.append(reopened); return true
        }
        given(simulator).connect(.any).willProduce { _ in state.session = .connected }
        let car = carPlay(simulator)
        try car.reattach()
        #expect(car.isAttached)
        #expect(state.windows == [otherPhone, reopened])
        #expect(state.launches == 0)
    }

    @Test func `should wait for the previous car's session to end before switching receivers`() throws {
        let simulator = MockCarPlaySimulator(), state = SessionState(.connected), pending = Presses()
        given(simulator).windows().willProduce { state.value == .disconnected ? [] : [self.carWindow] }
        given(simulator).session(of: .any).willProduce { _ in state.value }
        given(simulator).disconnect(.any).willProduce { _ in pending.count = 2 }
        let car = PhoneCarPlay(phone: "Test iPhone", simulator: simulator, display: MockDisplay(), pause: { _ in
            pending.count -= 1
            if pending.count == 0 { state.value = .disconnected }
        })
        try car.disconnect()
        #expect(!car.isAttached)
    }

    @Test func `should refuse to switch cars when the previous CarPlay session does not end`() {
        let simulator = MockCarPlaySimulator()
        given(simulator).windows().willReturn([carWindow])
        given(simulator).session(of: .any).willReturn(.connected)
        given(simulator).disconnect(.any).willReturn(())
        #expect(throws: PhoneCarPlayError.notDisconnected(phone: "Test iPhone")) { try carPlay(simulator).disconnect() }
    }

    @Test func `should follow the car when its window moves while CarPlay connects`() throws {
        let simulator = MockCarPlaySimulator()
        given(simulator).canCapture.willReturn(true)
        let movement = WindowMovement()
        let moved = HostWindow(number: carWindow.number, owner: carWindow.owner, title: carWindow.title,
                               frame: carWindow.frame.offsetBy(dx: 200, dy: 100))
        given(simulator).windows().willProduce { [movement.moved ? moved : self.carWindow] }
        given(simulator).session(of: .any).willProduce { $0.frame == moved.frame ? .connected : .connecting }
        let car = PhoneCarPlay(phone: "Test iPhone", simulator: simulator, display: MockDisplay(),
                               pause: { _ in movement.moved = true })
        try car.attach()
        #expect(car.isAttached)
    }
}

private final class WindowMovement: @unchecked Sendable { var moved = false }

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

private final class CarWindows: @unchecked Sendable {
    var windows: [HostWindow]
    var session: CarPlaySession = .connected
    var launches = 0
    init(_ windows: [HostWindow]) { self.windows = windows }
}
