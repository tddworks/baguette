import BaguetteDevice
import Foundation
import Mockable
import Testing
@testable import BaguetteDeviceFamilies

@Suite("PhoneCars")
struct PhoneCarsTests {
    @Test func `should disconnect the current car when another CarPlay receiver is chosen`() throws {
        let old = MockCarPlay(), next = MockCarPlay(), prefs = MockCarPreferences(), state = State()
        given(prefs).read(phone: .any).willReturn(nil)
        given(prefs).save(.any, phone: .any).willProduce { value, _ in state.saved = value }
        given(old).attach().willReturn(())
        given(old).disconnect().willProduce { state.disconnected = true }
        given(next).isAttached.willReturn(true)
        let cars = PhoneCars(phone: "phone", initial: .init(receiver: .simulator, identityDirectory: "/identity"),
                             preferences: prefs, make: { $0.receiver == .native ? next : old })
        try cars.attach()
        try cars.choose(.native, identityDirectory: nil)
        #expect(state.disconnected)
        #expect(cars.receiver == .native)
        #expect(!cars.isAttached)
        #expect(state.saved?.receiver == .native)
        #expect(state.saved?.identityDirectory == "/identity")
    }

    @Test func `should remember the screen chosen for the phone and tell its car`() throws {
        let car = MockCarPlay(), preferences = MockCarPreferences(), saved = Saved()
        let square = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)
        given(preferences).read(phone: .any).willReturn(nil)
        given(preferences).save(.any, phone: .any).willProduce { value, _ in saved.value = value }
        given(car).choose(screen: .any).willReturn(())
        given(car).screen.willReturn(square)
        let cars = PhoneCars(phone: "phone", initial: .init(receiver: .native, identityDirectory: nil),
                             preferences: preferences) { _ in car }

        try cars.choose(screen: square)

        #expect(cars.screen == square)
        #expect(saved.value?.screen == square)
        verify(car).choose(screen: .value(square)).called(1)
    }

    @Test func `should give a new car the screen chosen for the phone before`() throws {
        let car = MockCarPlay(), preferences = MockCarPreferences()
        let square = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)
        given(preferences).read(phone: .any).willReturn(.init(receiver: .native, identityDirectory: nil, screen: square))
        given(car).choose(screen: .any).willReturn(())
        given(car).attach().willReturn(())
        let cars = PhoneCars(phone: "phone", initial: .init(receiver: .native, identityDirectory: nil),
                             preferences: preferences) { _ in car }

        try cars.attach()

        verify(car).choose(screen: .value(square)).called(1)
    }

    @Test func `should keep the chosen screen when another receiver is chosen`() throws {
        let car = MockCarPlay(), preferences = MockCarPreferences(), saved = Saved()
        let square = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)
        given(preferences).read(phone: .any).willReturn(.init(receiver: .native, identityDirectory: nil, screen: square))
        given(preferences).save(.any, phone: .any).willProduce { value, _ in saved.value = value }
        let cars = PhoneCars(phone: "phone", initial: .init(receiver: .native, identityDirectory: nil),
                             preferences: preferences) { _ in car }

        try cars.choose(.simulator, identityDirectory: nil)

        #expect(saved.value?.screen == square)
    }

    @Test func `should take the screens its selected car takes`() {
        let car = MockCarPlay(), preferences = MockCarPreferences()
        let square = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)
        given(preferences).read(phone: .any).willReturn(nil)
        given(car).takes(.value(square)).willReturn(true)
        let cars = PhoneCars(phone: "phone", initial: .init(receiver: .native, identityDirectory: nil),
                             preferences: preferences) { _ in car }
        #expect(cars.takes(square))
    }

    @Test func `should remember the selected car when the same iPhone is opened again`() {
        let prefs = MockCarPreferences()
        given(prefs).read(phone: .value("phone")).willReturn(.init(receiver: .native, identityDirectory: "/saved"))
        let cars = PhoneCars(phone: "phone", initial: .init(receiver: .simulator, identityDirectory: nil),
                             preferences: prefs, make: { _ in MockCarPlay() })
        #expect(cars.receiver == .native)
        #expect(cars.identityDirectory == "/saved")
        #expect(cars.receivers == [.native, .simulator])
    }

    @Test func `should choose Baguette's bundled identity when no custom folder is supplied`() throws {
        let prefs = MockCarPreferences()
        given(prefs).read(phone: .any).willReturn(nil)
        given(prefs).save(.any, phone: .any).willReturn(())
        let cars = PhoneCars(phone: "phone", initial: .init(receiver: .simulator, identityDirectory: nil),
                             preferences: prefs, make: { _ in MockCarPlay() })
        try cars.choose(.native, identityDirectory: nil)
        #expect(cars.receiver == .native)
        #expect(cars.identityDirectory == nil)
    }

    @Test func `should choose Baguette's bundled identity when the custom folder is cleared`() throws {
        let prefs = MockCarPreferences()
        given(prefs).read(phone: .any).willReturn(nil)
        given(prefs).save(.any, phone: .any).willReturn(())
        let cars = PhoneCars(phone: "phone", initial: .init(receiver: .native, identityDirectory: "/custom"),
                             preferences: prefs, make: { _ in MockCarPlay() })
        try cars.choose(.native, identityDirectory: "  ")
        #expect(cars.receiver == .native)
        #expect(cars.identityDirectory == nil)
    }
    private final class State: @unchecked Sendable {
        var saved: CarPlayPreference?
        var disconnected = false
    }

    private final class Saved: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: CarPlayPreference?
        var value: CarPlayPreference? {
            get { lock.withLock { stored } }
            set { lock.withLock { stored = newValue } }
        }
    }
}
