import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("AccessoryLink")
struct AccessoryLinkTests {
    private let sync = Data([1, 4, 0xff, 0xff, 0x0f, 0xa0, 0x01, 0xf4, 4, 3, 10, 0, 2])

    @Test func `should introduce the car when its accessory link opens`() throws {
        var link = AccessoryLink()
        let bytes = link.start(at: 0)
        #expect(bytes.prefix(6) == Data([0xff, 0x55, 2, 0, 0xee, 0x10]))
        let packet = try AccessoryPacket(bytes: bytes.dropFirst(6))
        #expect(packet.control == 0x80)
        #expect(packet.payload.prefix(2) == Data([1, 4]))
        #expect(link.state == .negotiating)
    }

    @Test func `should wait for the iPhone to acknowledge the car before exchanging messages`() throws {
        var link = AccessoryLink()
        let ownSync = try AccessoryPacket(bytes: link.start(at: 0).dropFirst(6))
        let peer = AccessoryPacket(control: 0x80, sequence: 20, acknowledgement: 0, session: 0, payload: sync)
        let ack = try AccessoryPacket(bytes: link.receive(peer.bytes, at: 0).outgoing)
        #expect(ack.acknowledgement == 20)
        #expect(link.state == .negotiating)
        _ = link.receive(AccessoryPacket(control: 0x40, sequence: 20,
                                        acknowledgement: ownSync.sequence, session: 0).bytes, at: 1)
        #expect(link.state == .ready)
    }

    @Test func `should keep waiting when the iPhone acknowledges a different car message`() {
        var link = AccessoryLink()
        _ = link.start(at: 0)
        _ = link.receive(AccessoryPacket(control: 0x40, sequence: 20, acknowledgement: 0, session: 0).bytes, at: 1)
        #expect(link.state == .negotiating)
    }

    @Test func `should read the iPhone's message when the cable splits it across reads`() throws {
        var link = try ready()
        let message = AccessoryMessage(id: 0xaa00)
        let packet = AccessoryPacket(control: 0x40, sequence: 21, acknowledgement: 99,
                                     session: 10, payload: message.bytes)
        for byte in packet.bytes.dropLast() { #expect(link.receive(Data([byte]), at: 2).messages.isEmpty) }
        let result = link.receive(packet.bytes.suffix(1), at: 2)
        #expect(result.messages == [message])
        #expect(try AccessoryPacket(bytes: result.outgoing).acknowledgement == 21)
        #expect(link.receive(packet.bytes, at: 3).messages.isEmpty)
    }

    @Test func `should preserve the iPhone's message when it spans multiple link packets`() throws {
        var link = try ready()
        let message = AccessoryMessage(id: 0xaa02, parameters: [.init(id: 0, value: Data(repeating: 7, count: 32))])
        let first = AccessoryPacket(control: 0x40, sequence: 21, acknowledgement: 99,
                                    session: 10, payload: message.bytes.prefix(8))
        let second = AccessoryPacket(control: 0x40, sequence: 22, acknowledgement: 99,
                                     session: 10, payload: message.bytes.dropFirst(8))
        #expect(link.receive(first.bytes, at: 1).messages.isEmpty)
        #expect(link.receive(second.bytes, at: 2).messages == [message])
    }

    @Test func `should retry the car's introduction when the iPhone has not answered`() {
        var link = AccessoryLink()
        let sync = link.start(at: 0).dropFirst(6)
        #expect(link.tick(at: 499).isEmpty)
        #expect(link.tick(at: 500) == sync)
    }

    @Test func `should close the accessory link when the iPhone resets it`() throws {
        var link = try ready()
        _ = link.receive(AccessoryPacket(control: 0x10, sequence: 0, acknowledgement: 0, session: 0).bytes, at: 1)
        #expect(link.state == .closed)
        #expect(link.endReason == "iPhone reset")
        #expect(link.send(AccessoryMessage(id: 1), at: 2).isEmpty)
    }

    @Test func `should retry the car's message when the iPhone has not acknowledged it`() throws {
        var link = try ready()
        let bytes = link.send(AccessoryMessage(id: 0xaa01), at: 100)
        #expect(link.tick(at: 4099).isEmpty)
        #expect(link.tick(at: 4100) == bytes)
    }

    @Test func `should keep the car connected when the iPhone disables retransmission timers`() throws {
        var link = AccessoryLink()
        _ = link.start(at: 0)
        _ = link.receive(AccessoryPacket(control: 0xc0, sequence: 20, acknowledgement: 99, session: 0,
            payload: Data([1, 4, 0xff, 0xff, 0, 0, 0, 0, 0, 0, 10, 0, 2])).bytes, at: 0)
        _ = link.send(AccessoryMessage(id: 0xaa01), at: 0)
        #expect(link.tick(at: 100).isEmpty)
        #expect(link.tick(at: 10_000).isEmpty)
        #expect(link.state == .ready)
    }

    private func ready() throws -> AccessoryLink {
        var link = AccessoryLink()
        let own = try AccessoryPacket(bytes: link.start(at: 0).dropFirst(6))
        _ = link.receive(AccessoryPacket(control: 0xc0, sequence: 20, acknowledgement: own.sequence,
                                        session: 0, payload: sync).bytes, at: 0)
        #expect(link.state == .ready)
        return link
    }
}
