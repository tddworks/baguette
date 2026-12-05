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
}
