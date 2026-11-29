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
        let carPlay = ReceiverCarPlay(make: { car })
        try carPlay.attach()
        #expect(carPlay.isAttached)
        let binding = try carPlay.display.resolve()
        #expect(binding.kind == .carPlay)
        #expect(binding.size == Size(width: 1280, height: 720))
    }

    @Test func `should show no car's screen when the native receiver has no picture`() {
        let car = MockReceivingCar()
        given(car).attach().willThrow(Refusal.noPhone)
        let carPlay = ReceiverCarPlay(make: { car })
        #expect(!carPlay.isAttached)
        #expect(throws: Refusal.self) { try carPlay.attach() }
        #expect(throws: (any Error).self) { try carPlay.display.resolve() }
    }

    @Test func `should report the missing identity when the native car cannot be created`() {
        let carPlay = ReceiverCarPlay(make: { throw Refusal.noIdentity })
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
        let carPlay = ReceiverCarPlay(make: { car })
        try carPlay.attach()
        #expect(carPlay.display.input().tap(at: Point(x: 640, y: 180), size: Size(width: 1280, height: 720), duration: 0, edge: nil))
        #expect(reports.contacts == [Contact(x: 0.5, y: 0.25)])
        #expect(reports.wasDown)
        #expect(!reports.touching)
    }

    @Test func `should refuse a touch when the car has no screen`() {
        let carPlay = ReceiverCarPlay(make: { throw Refusal.noPhone })
        #expect(!carPlay.display.input().tap(at: Point(x: 1, y: 1), size: Size(width: 1280, height: 720), duration: 0, edge: nil))
    }

    @Test func `should refuse two fingers when the car accepts one contact`() throws {
        let car = MockReceivingCar()
        given(car).attach().willReturn(())
        given(car).hasPicture.willReturn(true)
        let carPlay = ReceiverCarPlay(make: { car })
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
        let carPlay = ReceiverCarPlay(make: { attempts.next() == 1 ? first : second })
        try carPlay.attach()
        try carPlay.reattach()
        #expect(try carPlay.display.resolve().size == Size(width: 800, height: 480))
    }

    @Test func `should refuse capture when the car has not attached`() {
        let carPlay = ReceiverCarPlay(make: { throw Refusal.noPhone })
        let screen = carPlay.display.screen()
        #expect(throws: (any Error).self) { try screen.start { _ in } }
        screen.stop()
    }

    @Test func `should offer the receiving car's screen when CarPlay is attached`() throws {
        let car = MockReceivingCar(), screen = MockScreen()
        given(car).attach().willReturn(())
        given(car).screen().willReturn(screen)
        let carPlay = ReceiverCarPlay(make: { car })
        try carPlay.attach()
        #expect(carPlay.display.screen() === screen)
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

    private enum Refusal: Error { case noPhone, noIdentity }
    private final class Reports: @unchecked Sendable {
        let lock = NSLock()
        var contacts: [Contact] = []
        var touching = false
        var wasDown = false
    }
}
