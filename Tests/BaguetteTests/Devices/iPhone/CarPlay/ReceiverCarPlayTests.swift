import BaguetteDevice
import Foundation
import Mockable
import Testing
@testable import BaguetteDeviceFamilies

@Suite("ReceiverCarPlay")
struct ReceiverCarPlayTests {
    @Test func `should show the car's screen when the native receiver has a picture`() throws {
        let car = MockReceivingCar()
        given(car).attach().willReturn(())
        given(car).hasPicture.willReturn(true)
        given(car).size.willReturn(Size(width: 1280, height: 720))
        let carPlay = ReceiverCarPlay(make: { _ in car })
        try carPlay.attach()
        #expect(carPlay.isAttached)
        let binding = try carPlay.display.resolve()
        #expect(binding.kind == .carPlay)
        #expect(binding.size == Size(width: 1280, height: 720))
    }

    @Test func `should show no car's screen when the native receiver has no picture`() {
        let car = MockReceivingCar()
        given(car).attach().willThrow(Refusal.noPhone)
        let carPlay = ReceiverCarPlay(make: { _ in car })
        #expect(!carPlay.isAttached)
        #expect(throws: Refusal.self) { try carPlay.attach() }
        #expect(throws: (any Error).self) { try carPlay.display.resolve() }
    }

    @Test func `should report the missing identity when the native car cannot be created`() {
        let carPlay = ReceiverCarPlay(make: { _ in throw Refusal.noIdentity })
        #expect(throws: Refusal.self) { try carPlay.attach() }
        #expect(!carPlay.isAttached)
    }

    @Test func `should touch the car in device points when its screen receives a tap`() throws {
        let car = MockReceivingCar(), reports = Reports()
        given(car).attach().willReturn(())
        given(car).hasPicture.willReturn(true)
        given(car).report(.any, touching: .any, edge: .any).willProduce { contacts, touching, _ in
            reports.lock.withLock { reports.contacts = contacts; reports.touching = touching; reports.wasDown = reports.wasDown || touching }
            return true
        }
        let carPlay = ReceiverCarPlay(make: { _ in car })
        try carPlay.attach()
        #expect(carPlay.display.input().tap(at: Point(x: 640, y: 180), size: Size(width: 1280, height: 720), duration: 0, edge: nil))
        #expect(reports.contacts == [Contact(x: 0.5, y: 0.25)])
        #expect(reports.wasDown)
        #expect(!reports.touching)
    }

    @Test func `should refuse a touch when the car has no screen`() {
        let carPlay = ReceiverCarPlay(make: { _ in throw Refusal.noPhone })
        #expect(!carPlay.display.input().tap(at: Point(x: 1, y: 1), size: Size(width: 1280, height: 720), duration: 0, edge: nil))
    }

    @Test func `should refuse two fingers when the car accepts one contact`() throws {
        let car = MockReceivingCar()
        given(car).attach().willReturn(())
        given(car).hasPicture.willReturn(true)
        let carPlay = ReceiverCarPlay(make: { _ in car })
        try carPlay.attach()
        #expect(!carPlay.display.input().touch2(phase: .down, first: Point(x: 1, y: 1), second: Point(x: 2, y: 2),
                                               size: Size(width: 1280, height: 720)))
    }

    @Test func `should show a fresh car when CarPlay is reattached`() throws {
        let first = MockReceivingCar(), second = MockReceivingCar(), attempts = Attempts()
        for car in [first, second] {
            given(car).attach().willReturn(())
            given(car).hasPicture.willReturn(true)
            given(car).stop().willReturn(())
        }
        given(second).size.willReturn(Size(width: 800, height: 480))
        let carPlay = ReceiverCarPlay(make: { _ in attempts.next() == 1 ? first : second })
        try carPlay.attach()
        try carPlay.reattach()
        #expect(try carPlay.display.resolve().size == Size(width: 800, height: 480))
    }

    @Test func `should refuse capture when the car has not attached`() {
        let carPlay = ReceiverCarPlay(make: { _ in throw Refusal.noPhone })
        let screen = carPlay.display.screen()
        #expect(throws: (any Error).self) { try screen.start { _ in } }
        screen.stop()
    }

    @Test func `should show the receiving car's screen when CarPlay is attached`() throws {
        let car = MockReceivingCar(), screen = MockScreen()
        given(car).attach().willReturn(())
        given(car).screen().willReturn(screen)
        given(screen).start(onFrame: .any).willReturn(())
        let carPlay = ReceiverCarPlay(make: { _ in car })
        try carPlay.attach()
        try carPlay.display.screen().start { _ in }
        verify(screen).start(onFrame: .any).called(1)
    }

    @Test func `should keep showing CarPlay to a viewer when CarPlay is reattached`() throws {
        let first = MockReceivingCar(), second = MockReceivingCar(), attempts = Attempts()
        let firstScreen = MockScreen(), secondScreen = MockScreen(), started = Started()
        for (car, screen) in [(first, firstScreen), (second, secondScreen)] {
            given(car).attach().willReturn(())
            given(car).hasPicture.willReturn(true)
            given(car).stop().willReturn(())
            given(car).screen().willReturn(screen)
            given(screen).start(onFrame: .any).willProduce { _ in started.record(screen) }
            given(screen).stop().willReturn(())
        }
        let carPlay = ReceiverCarPlay(make: { _ in attempts.next() == 1 ? first : second })
        try carPlay.attach()
        try carPlay.display.screen().start { _ in }

        try carPlay.reattach()

        #expect(started.screens.last === secondScreen)
    }

    @Test func `should make the car with the screen chosen for it`() throws {
        let car = MockReceivingCar(), asked = Asked()
        given(car).attach().willReturn(())
        given(car).hasPicture.willReturn(true)
        let square = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)
        let carPlay = ReceiverCarPlay(make: { screen in asked.record(screen); return car })
        try carPlay.choose(screen: square)
        try carPlay.attach()
        #expect(asked.screens == [square])
        #expect(carPlay.screen == square)
    }

    @Test func `should make the car with the standard screen when none is chosen`() throws {
        let car = MockReceivingCar(), asked = Asked()
        given(car).attach().willReturn(())
        given(car).hasPicture.willReturn(true)
        let carPlay = ReceiverCarPlay(make: { screen in asked.record(screen); return car })
        try carPlay.attach()
        #expect(asked.screens == [.standard])
        #expect(carPlay.screen == .standard)
    }

    @Test func `should attach no car when a screen is chosen while none is attached`() throws {
        let asked = Asked()
        let carPlay = ReceiverCarPlay(make: { screen in asked.record(screen); return MockReceivingCar() })
        try carPlay.choose(screen: CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44))
        #expect(asked.screens.isEmpty)
    }

    @Test func `should show a fresh car when another screen is chosen while attached`() throws {
        let first = MockReceivingCar(), second = MockReceivingCar(), asked = Asked()
        for car in [first, second] {
            given(car).attach().willReturn(())
            given(car).hasPicture.willReturn(true)
            given(car).stop().willReturn(())
        }
        let square = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)
        let carPlay = ReceiverCarPlay(make: { screen in asked.record(screen); return asked.screens.count == 1 ? first : second })
        try carPlay.attach()
        try carPlay.choose(screen: square)
        #expect(asked.screens == [.standard, square])
        verify(first).stop().called(1)
        #expect(carPlay.isAttached)
    }

    @Test func `should keep the car when the screen it has is chosen again`() throws {
        let car = MockReceivingCar(), asked = Asked()
        given(car).attach().willReturn(())
        given(car).hasPicture.willReturn(true)
        let carPlay = ReceiverCarPlay(make: { screen in asked.record(screen); return car })
        try carPlay.attach()
        try carPlay.choose(screen: .standard)
        #expect(asked.screens == [.standard])
    }

    @Test func `should keep showing CarPlay to a viewer when another screen is chosen for the car`() throws {
        let first = MockReceivingCar(), second = MockReceivingCar(), asked = Asked()
        let firstScreen = MockScreen(), secondScreen = MockScreen(), started = Started()
        for (car, screen) in [(first, firstScreen), (second, secondScreen)] {
            given(car).attach().willReturn(())
            given(car).hasPicture.willReturn(true)
            given(car).stop().willReturn(())
            given(car).screen().willReturn(screen)
            given(screen).start(onFrame: .any).willProduce { _ in started.record(screen) }
            given(screen).stop().willReturn(())
        }
        let carPlay = ReceiverCarPlay(make: { screen in asked.record(screen); return asked.screens.count == 1 ? first : second })
        try carPlay.attach()
        try carPlay.display.screen().start { _ in }

        try carPlay.choose(screen: CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44))

        #expect(started.screens.last === secondScreen)
        verify(firstScreen).stop().called(1)
    }

    @Test func `should move a viewer to the car attached after CarPlay was disconnected`() throws {
        let first = MockReceivingCar(), second = MockReceivingCar(), attempts = Attempts()
        let firstScreen = MockScreen(), secondScreen = MockScreen(), started = Started()
        for (car, screen) in [(first, firstScreen), (second, secondScreen)] {
            given(car).attach().willReturn(())
            given(car).hasPicture.willReturn(true)
            given(car).stop().willReturn(())
            given(car).screen().willReturn(screen)
            given(screen).start(onFrame: .any).willProduce { _ in started.record(screen) }
            given(screen).stop().willReturn(())
        }
        let carPlay = ReceiverCarPlay(make: { _ in attempts.next() == 1 ? first : second })
        try carPlay.attach()
        try carPlay.display.screen().start { _ in }

        carPlay.disconnect()
        try carPlay.attach()

        #expect(started.screens.last === secondScreen)
    }

    @Test func `should attach again when a screen whose switch failed is chosen once more`() throws {
        let first = MockReceivingCar(), second = MockReceivingCar(), attempts = Attempts(), tries = Attempts()
        given(first).attach().willReturn(())
        given(first).hasPicture.willReturn(true)
        given(first).stop().willReturn(())
        given(second).attach().willProduce { if tries.next() == 1 { throw Refusal.noPhone } }
        given(second).hasPicture.willReturn(true)
        given(second).stop().willReturn(())
        let square = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)
        let carPlay = ReceiverCarPlay(make: { _ in attempts.next() == 1 ? first : second })
        try carPlay.attach()

        #expect(throws: Refusal.self) { try carPlay.choose(screen: square) }
        try carPlay.choose(screen: square)

        #expect(carPlay.isAttached)
        verify(second).attach().called(2)
    }

    @Test func `should finish a screen switch while a viewer starts watching at the same moment`() throws {
        let first = MockReceivingCar(), second = MockReceivingCar(), attempts = Attempts()
        let screen = MockScreen(), viewerStarted = DispatchSemaphore(value: 0), switched = DispatchSemaphore(value: 0)
        given(screen).start(onFrame: .any).willReturn(())
        given(screen).stop().willReturn(())
        for car in [first, second] {
            given(car).hasPicture.willReturn(true)
            given(car).stop().willReturn(())
            given(car).screen().willReturn(screen)
        }
        given(first).attach().willReturn(())
        let carPlay = ReceiverCarPlay(make: { _ in attempts.next() == 1 ? first : second })
        try carPlay.attach()
        // A viewer holding its screen starts while the new car attaches: it
        // takes the shared screen's lock, then asks for the car.
        let view = carPlay.display.screen()
        // Threads of their own, not the shared GCD pool: under a busy parallel
        // run a queued block can wait past any timeout before it even starts.
        given(second).attach().willProduce {
            Thread {
                try? view.start { _ in }
                viewerStarted.signal()
            }.start()
            Thread.sleep(forTimeInterval: 0.2)
        }

        Thread {
            try? carPlay.choose(screen: CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44))
            switched.signal()
        }.start()

        #expect(switched.wait(timeout: .now() + 30) == .success)
        #expect(viewerStarted.wait(timeout: .now() + 30) == .success)
    }

    @Test func `should move viewers to the new car when the same screen is chosen again after moving them failed`() throws {
        let first = MockReceivingCar(), second = MockReceivingCar(), attempts = Attempts(), starts = Attempts()
        let firstScreen = MockScreen(), secondScreen = MockScreen(), started = Started()
        given(firstScreen).start(onFrame: .any).willProduce { _ in started.record(firstScreen) }
        given(firstScreen).stop().willReturn(())
        given(secondScreen).start(onFrame: .any).willProduce { _ in
            if starts.next() == 1 { throw Refusal.noPhone }
            started.record(secondScreen)
        }
        given(secondScreen).stop().willReturn(())
        for (car, screen) in [(first, firstScreen), (second, secondScreen)] {
            given(car).attach().willReturn(())
            given(car).hasPicture.willReturn(true)
            given(car).stop().willReturn(())
            given(car).screen().willReturn(screen)
        }
        let square = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)
        let carPlay = ReceiverCarPlay(make: { _ in attempts.next() == 1 ? first : second })
        try carPlay.attach()
        try carPlay.display.screen().start { _ in }

        #expect(throws: Refusal.self) { try carPlay.choose(screen: square) }
        try carPlay.choose(screen: square)

        #expect(started.screens.last === secondScreen)
    }

    @Test func `should make a car for another screen chosen while viewers are still behind`() throws {
        let cars = (0..<3).map { _ in MockReceivingCar() }, attempts = Attempts(), starts = Attempts(), asked = Asked()
        let screens = (0..<3).map { _ in MockScreen() }
        given(screens[0]).start(onFrame: .any).willReturn(())
        given(screens[1]).start(onFrame: .any).willProduce { _ in if starts.next() == 1 { throw Refusal.noPhone } }
        given(screens[2]).start(onFrame: .any).willReturn(())
        for (car, screen) in zip(cars, screens) {
            given(car).attach().willReturn(())
            given(car).hasPicture.willReturn(true)
            given(car).stop().willReturn(())
            given(car).screen().willReturn(screen)
            given(screen).stop().willReturn(())
        }
        let square = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)
        let carPlay = ReceiverCarPlay(make: { screen in asked.record(screen); return cars[attempts.next() - 1] })
        try carPlay.attach()
        try carPlay.display.screen().start { _ in }
        #expect(throws: Refusal.self) { try carPlay.choose(screen: square) }

        try carPlay.choose(screen: .standard)

        #expect(asked.screens == [.standard, square, .standard])
    }

    @Test func `should take any screen a phone can be told about`() {
        let carPlay = ReceiverCarPlay(make: { _ in MockReceivingCar() })
        #expect(carPlay.takes(CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)))
        #expect(!carPlay.takes(CarScreen(width: 1088, height: 1088, physicalWidthMm: 0)))
    }

    @Test func `should explain how to connect when the native car has no picture`() {
        #expect(NativeCarPlayError.noPicture.localizedDescription.contains("unlock"))
        #expect(NativeCarPlayError.identityDirectoryMissing.localizedDescription.contains("BAGUETTE_CARPLAY_IDENTITY_DIR"))
    }

    private final class Attempts: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func next() -> Int { lock.withLock { count += 1; return count } }
    }

    private final class Asked: @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [CarScreen] = []
        var screens: [CarScreen] { lock.withLock { asked } }
        func record(_ screen: CarScreen) { lock.withLock { asked.append(screen) } }
    }

    private final class Started: @unchecked Sendable {
        private let lock = NSLock()
        private var started: [MockScreen] = []
        var screens: [MockScreen] { lock.withLock { started } }
        func record(_ screen: MockScreen) { lock.withLock { started.append(screen) } }
    }

    private enum Refusal: Error { case noPhone, noIdentity }
    private final class Reports: @unchecked Sendable {
        let lock = NSLock()
        var contacts: [Contact] = []
        var touching = false
        var wasDown = false
    }
}
