import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("Digitizer event")
struct DigitizerEventTests {
    private let three = [CGPoint(x: 0.25, y: 0.5), CGPoint(x: 0.5, y: 0.4), CGPoint(x: 0.75, y: 0.6)]

    @Test func `should hold several fingers under a hand at their middle, a finger each with its own identity`() throws {
        let event = try #require(DigitizerEvent(points: three, identifiers: [7, 8, 9], phase: .move))

        #expect(event.transducer == .hand)
        #expect(event.identifier == 7)
        #expect(event.at == CGPoint(x: 0.5, y: 0.5))
        #expect(event.phase == .move)
        #expect(event.fingers == [
            .init(index: 0, identifier: 7, at: three[0]),
            .init(index: 1, identifier: 8, at: three[1]),
            .init(index: 2, identifier: 9, at: three[2]),
        ])
    }

    @Test func `should hold one finger under a finger at its point, as a tap always has`() {
        let event = DigitizerEvent(point: CGPoint(x: 0.3, y: 0.9), identifier: 4, phase: .down)

        #expect(event.transducer == .finger)
        #expect(event.at == CGPoint(x: 0.3, y: 0.9))
        #expect(event.fingers == [.init(index: 0, identifier: 4, at: CGPoint(x: 0.3, y: 0.9))])
    }

    @Test func `should take a record per event, the parent's and one for each finger`() throws {
        #expect(try #require(DigitizerEvent(points: three, identifiers: [1, 2, 3], phase: .up)).records == 4)
        #expect(DigitizerEvent(point: .zero, identifier: 1, phase: .up).records == 2)
    }

    @Test func `should describe no touch when there are no fingers or their identities don't pair up`() {
        #expect(DigitizerEvent(points: [], identifiers: [], phase: .down) == nil)
        #expect(DigitizerEvent(points: three, identifiers: [1, 2], phase: .down) == nil)
    }
}
