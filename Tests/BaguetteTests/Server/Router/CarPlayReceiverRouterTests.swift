import Foundation
import HTTPTypes
import HummingbirdTesting
import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDevice

@Suite("CarPlay receiver router")
struct CarPlayReceiverRouterTests {
    @Test func `should offer the phone's CarPlay receivers under both device routes`() async throws {
        let car = MockCarPlay()
        given(car).receivers.willReturn([.native, .simulator])
        given(car).receiver.willReturn(.native)
        given(car).identityDirectory.willReturn("/identity")
        try await InProcessServer(devices: routeDevices { $0.register(.carPlay) { car } }).test { client in
            for path in bothTrees("carplay-receiver") {
                let result = try await client.send(.get, path)
                #expect(result.status == .ok)
                #expect(result.json["receiver"] as? String == "native")
                #expect((result.json["receivers"] as? [String]) == ["native", "simulator"])
            }
        }
    }

    @Test func `should select the requested car before the next CarPlay connection`() async throws {
        let car = MockCarPlay()
        given(car).choose(.value(.simulator), identityDirectory: .any).willReturn(())
        given(car).receivers.willReturn([.native, .simulator])
        given(car).receiver.willReturn(.simulator)
        given(car).identityDirectory.willReturn(nil)
        try await InProcessServer(devices: routeDevices { $0.register(.carPlay) { car } }).test { client in
            let result = try await client.send(.post, "/devices/U/carplay-receiver", body: #"{"receiver":"simulator"}"#)
            #expect(result.status == .ok)
            #expect(result.json["receiver"] as? String == "simulator")
            #expect(await client.status(.post, "/devices/U/carplay-receiver", body: #"{"receiver":"unknown"}"#) == .badRequest)
        }
    }
}
