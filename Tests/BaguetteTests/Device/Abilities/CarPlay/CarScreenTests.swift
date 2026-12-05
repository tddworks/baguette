import Foundation
import Mockable
import Testing
@testable import BaguetteDevice

@Suite("CarScreen")
struct CarScreenTests {
    @Test func `should attach the car it has when asked for the standard screen`() throws {
        let car = OwnScreenCar()
        try car.attach(screen: .standard)
        #expect(car.attached)
    }

    @Test func `should refuse a screen other than the car's own when the car cannot take another`() {
        let car = OwnScreenCar()
        let square = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)
        #expect(throws: CarScreenError.fixed(square)) { try car.attach(screen: square) }
        #expect(!car.attached)
    }

    @Test func `should take only the standard screen when the car's screen is its own`() {
        let car = OwnScreenCar()
        #expect(car.takes(.standard))
        #expect(!car.takes(CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)))
    }

    /// A car whose screen is its own, as a simulator's TVOut or Apple's
    /// CarPlay Simulator window is: it plays no `attach(screen:)` of its own.
    private final class OwnScreenCar: CarPlay, @unchecked Sendable {
        var attached = false
        var isAttached: Bool { attached }
        func attach() throws { attached = true }
        func reattach() throws { attached = true }
        var display: any Display { MockDisplay() }
    }
}
