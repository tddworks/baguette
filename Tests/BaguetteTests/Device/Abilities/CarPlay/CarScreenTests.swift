import Foundation
import Mockable
import Testing
@testable import BaguetteDevice

/// The car's screen: what a car tells the phone it has, chosen for the car.
@Suite("CarScreen")
struct CarScreenTests {
    private let square = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)

    @Test func `should have the standard screen when none is chosen for a car whose screen is its own`() {
        #expect(OwnScreenCar().screen == .standard)
    }

    @Test func `should keep the standard screen when it is chosen for a car whose screen is its own`() throws {
        let car = OwnScreenCar()
        try car.choose(screen: .standard)
        #expect(car.screen == .standard)
    }

    @Test func `should refuse a screen other than the car's own when the car cannot take another`() {
        #expect(throws: CarScreenError.fixed(square)) { try OwnScreenCar().choose(screen: square) }
    }

    @Test func `should take only the standard screen when the car's screen is its own`() {
        let car = OwnScreenCar()
        #expect(car.takes(.standard))
        #expect(!car.takes(square))
    }

    /// A car whose screen is its own, as a simulator's TVOut or Apple's
    /// CarPlay Simulator window is: it plays none of the screen members itself.
    private final class OwnScreenCar: CarPlay, @unchecked Sendable {
        var attached = false
        var isAttached: Bool { attached }
        func attach() throws { attached = true }
        func reattach() throws { attached = true }
        var display: any Display { MockDisplay() }
    }
}
