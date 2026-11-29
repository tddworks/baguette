import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("AccessoryPacket")
struct AccessoryPacketTests {
    @Test func `should preserve the car's message across an accessory link`() throws {
        let packet = AccessoryPacket(control: 0x40, sequence: 254, acknowledgement: 12,
                                     session: 10, payload: Data([0x40, 0x40, 0, 6, 0xaa, 0]))
        #expect(try AccessoryPacket(bytes: packet.bytes) == packet)
        #expect(packet.bytes.prefix(4) == Data([0xff, 0x5a, 0, 16]))
        #expect(packet.bytes.prefix(9).reduce(UInt8(0), &+) == 0)
        #expect(packet.bytes.dropFirst(9).reduce(UInt8(0), &+) == 0)
    }

    @Test func `should refuse the car's message when its link checksum is damaged`() {
        let packet = AccessoryPacket(control: 0x40, sequence: 1, acknowledgement: 0,
                                     session: 10, payload: Data([1, 2]))
        for index in [2, 4, 8, 9, 11] {
            var bytes = packet.bytes
            bytes[index] ^= 1
            #expect(throws: (any Error).self) { try AccessoryPacket(bytes: bytes) }
        }
    }

    @Test func `should acknowledge the iPhone without adding a message`() throws {
        let packet = AccessoryPacket(control: 0x40, sequence: 3, acknowledgement: 4, session: 0)
        #expect(packet.bytes.count == 9)
        #expect(try AccessoryPacket(bytes: packet.bytes) == packet)
    }

    @Test func `should refuse the car's message when its link envelope is incomplete`() {
        let packet = AccessoryPacket(control: 0x40, sequence: 1, acknowledgement: 0, session: 10,
                                     payload: Data([1]))
        for count in 0..<packet.bytes.count {
            #expect(throws: (any Error).self) { try AccessoryPacket(bytes: packet.bytes.prefix(count)) }
        }
    }

    @Test func `should preserve repeated accessory details in the car's message`() throws {
        let message = AccessoryMessage(id: 0x1d01, parameters: [
            .init(id: 0, value: Data("Baguette\0".utf8)),
            .init(id: 17, value: Data([1])), .init(id: 17, value: Data([2]))])
        #expect(try AccessoryMessage(bytes: message.bytes) == message)
        #expect(message.bytes.prefix(2) == Data([0x40, 0x40]))
    }

    @Test func `should refuse accessory details when their length crosses the message boundary`() {
        for bytes: Data in [Data([0x40, 0x40, 0, 10, 0xaa, 0, 0, 5, 0, 0]),
                            Data([0x40, 0x40, 0, 10, 0xaa, 0, 0, 0, 0, 0]),
                            Data([0x40, 0x40, 0, 6, 0xaa, 0, 0])] {
            #expect(throws: (any Error).self) { try AccessoryMessage(bytes: bytes) }
        }
    }
}
