import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("CarSessionFacts")
struct CarSessionFactsTests {
    @Test func `should ask for the iPhone's clock when the car synchronizes its stream`() {
        let stamp = Data([1, 2, 3, 4, 5, 6, 7, 8])
        let packet = CarTiming.request(timestamp: stamp)
        #expect(packet.count == 32)
        #expect(packet.prefix(4) == Data([0x80, 210, 0, 7]))
        #expect(packet.suffix(8) == stamp)
    }

    @Test func `should preserve the iPhone's clock request when answering with the car's time`() throws {
        let original = Data([1, 2, 3, 4, 5, 6, 7, 8]), now = Data([8, 7, 6, 5, 4, 3, 2, 1])
        let reply = try #require(CarTiming.answer(CarTiming.request(timestamp: original), timestamp: now))
        #expect(reply[1] == 211)
        #expect(reply[8..<16] == original)
        #expect(reply[16..<24] == now)
        #expect(reply[24..<32] == now)
    }

    @Test func `should ignore a clock packet when it is not a complete request`() {
        for packet in [Data(), Data(repeating: 0, count: 32)] {
            #expect(CarTiming.answer(packet, timestamp: Data(count: 8)) == nil)
        }
    }

    @Test func `should express the car's wall clock in the iPhone's timing epoch`() {
        #expect(CarTiming.timestamp(unix: 0) == Data([0x83, 0xaa, 0x7e, 0x80, 0, 0, 0, 0]))
        #expect(CarTiming.timestamp(unix: 0.5) == Data([0x83, 0xaa, 0x7e, 0x80, 0x80, 0, 0, 0]))
    }

    @Test func `should invite the iPhone when it announces CarPlay is available`() {
        let group = AccessoryMessage.Parameter(id: 0, value: Data([1])).bytes
        for id: UInt16 in [0, 1] {
            #expect(CarAvailability(AccessoryMessage(id: 0x4300, parameters: [.init(id: id, value: group)])).acceptsSession)
        }
    }

    @Test func `should stop inviting the iPhone when it announces CarPlay is unavailable`() {
        let group = AccessoryMessage.Parameter(id: 0, value: Data([0])).bytes
        #expect(!CarAvailability(AccessoryMessage(id: 0x4300, parameters: [.init(id: 0, value: group)])).acceptsSession)
        #expect(!CarAvailability(AccessoryMessage(id: 0x4300)).acceptsSession)
        #expect(!CarAvailability(AccessoryMessage(id: 0xaa05)).acceptsSession)
        #expect(!CarAvailability(AccessoryMessage(id: 0x4300, parameters: [.init(id: 0, value: Data([0, 0]))])).acceptsSession)
    }
}
