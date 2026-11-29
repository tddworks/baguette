import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("CarPlayRoute")
struct CarPlayRouteTests {
    @Test func `should use Apple's car when no native receiver is requested`() {
        #expect(CarPlayRoute(environment: [:]) == .simulator)
    }

    @Test func `should use Baguette as the car when the native receiver is requested`() {
        let route = CarPlayRoute(environment: ["BAGUETTE_CARPLAY_RECEIVER": "native", "BAGUETTE_CARPLAY_IDENTITY_DIR": "/identity"])
        #expect(route == .native(directory: URL(fileURLWithPath: "/identity")))
    }

    @Test func `should choose the bundled identity when the native car has no custom directory`() {
        #expect(CarPlayRoute(environment: ["BAGUETTE_CARPLAY_RECEIVER": "native"]) == .native(directory: nil))
    }
}
