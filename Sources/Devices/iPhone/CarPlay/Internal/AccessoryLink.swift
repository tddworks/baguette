import Foundation

/// A reliable accessory conversation, independent of USB/Bluetooth and wall
/// clocks. The transport supplies monotonically increasing milliseconds.
struct AccessoryLink {
    enum State: Equatable { case idle, negotiating, ready, closed }
    struct Receipt { var outgoing = Data(); var messages: [AccessoryMessage] = [] }
    private struct Pending { let packet: AccessoryPacket; var deadline: UInt64; var attempts = 0 }
    private(set) var state: State = .idle
    private(set) var endReason: String?
    private var incoming = Data()
    private var controlBytes = Data()
    private var sequence: UInt8 = 99
    private var received: UInt8 = 0
    private var peerIntroduced = false
    private var nextIntroduction: UInt64 = 0
    private var negotiationStarted: UInt64 = 0
    private var window = 4
    private var maximumPacket = 65_535
    private var retryAfter: UInt64 = 4_000
    private var retries = 4
    private var pending: [Pending] = []
    private var queued: [Data] = []

    mutating func start(at now: UInt64) -> Data {
        guard state == .idle else { return Data() }
        state = .negotiating
        negotiationStarted = now
        nextIntroduction = now + 500
        return Data([0xff, 0x55, 2, 0, 0xee, 0x10]) + introduction.bytes
    }

    private var introduction: AccessoryPacket {
        AccessoryPacket(control: 0x80, sequence: 99, acknowledgement: 0, session: 0,
                        payload: Data([1, 4, 0xff, 0xff, 0, 0, 0, 0, 0, 0, 10, 0, 2, 11, 2, 1, 12, 1, 2]))
    }

    mutating func receive(_ bytes: Data, at now: UInt64) -> Receipt {
        guard state == .negotiating || state == .ready else { return Receipt() }
        incoming.append(bytes)
        guard incoming.count <= 131_070 else { close(); return Receipt() }
        var result = Receipt()
        while incoming.count >= 9 {
            let b = Array(incoming.prefix(9))
            guard b[0] == 0xff, b[1] == 0x5a else { incoming.removeFirst(); continue }
            let length = AccessoryWire.word(b, at: 2)
            guard length >= 9, b.reduce(UInt8(0), &+) == 0 else { incoming.removeFirst(); continue }
            guard incoming.count >= length else { break }
            let data = Data(incoming.prefix(length)); incoming.removeFirst(length)
            guard let packet = try? AccessoryPacket(bytes: data) else { continue }
            if packet.control & 0x10 != 0 { close("iPhone reset"); break }
            if packet.control & 0x80 != 0, state == .negotiating {
                let sync = Array(packet.payload)
                guard sync.count >= 13, sync[0] == 1, (1...127).contains(sync[1]),
                      AccessoryWire.word(sync, at: 2) >= 11,
                      (sync.count - 10).isMultiple(of: 3) else { close(); break }
                window = Int(sync[1]); maximumPacket = AccessoryWire.word(sync, at: 2)
                retryAfter = UInt64(AccessoryWire.word(sync, at: 4))
                retries = Int(sync[8])
                peerIntroduced = true; received = packet.sequence
                result.outgoing.append(acknowledgement.bytes)
            }
            if packet.control & 0x40 != 0 {
                if state == .negotiating, peerIntroduced, packet.acknowledgement == 99 { state = .ready }
                pending.removeAll { packet.acknowledgement &- $0.packet.sequence < 128 }
                result.outgoing.append(flush(at: now))
            }
            if state == .ready, packet.control & ~0x40 == 0, !packet.payload.isEmpty {
                if packet.sequence == received &+ 1 {
                    received = packet.sequence
                    if packet.session == 10 {
                        controlBytes.append(packet.payload)
                        guard controlBytes.count <= 131_070 else { close(); break }
                        while controlBytes.count >= 6 {
                            let header = Array(controlBytes.prefix(6))
                            let size = AccessoryWire.word(header, at: 2)
                            guard header[0] == 0x40, header[1] == 0x40, size >= 6 else { close(); break }
                            guard controlBytes.count >= size else { break }
                            let messageBytes = Data(controlBytes.prefix(size)); controlBytes.removeFirst(size)
                            guard let message = try? AccessoryMessage(bytes: messageBytes) else { close(); break }
                            result.messages.append(message)
                        }
                    }
                }
                result.outgoing.append(acknowledgement.bytes)
            }
            if state == .closed { break }
        }
        return result
    }

    mutating func send(_ message: AccessoryMessage, at now: UInt64) -> Data {
        guard state == .ready else { return Data() }
        let bytes = message.bytes
        let limit = maximumPacket - 10
        var offset = 0
        while offset < bytes.count {
            guard queued.count < 64 else { close(); return Data() }
            queued.append(Data(bytes.dropFirst(offset).prefix(limit)))
            offset += min(limit, bytes.count - offset)
        }
        return flush(at: now)
    }

    private mutating func flush(at now: UInt64) -> Data {
        guard state == .ready else { return Data() }
        var output = Data()
        while pending.count < window, !queued.isEmpty {
            sequence &+= 1
            let packet = AccessoryPacket(control: 0x40, sequence: sequence, acknowledgement: received,
                                         session: 10, payload: queued.removeFirst())
            pending.append(Pending(packet: packet, deadline: now + retryAfter))
            output.append(packet.bytes)
        }
        return output
    }

    mutating func tick(at now: UInt64) -> Data {
        if state == .negotiating {
            if now - negotiationStarted >= 25_000 { close("negotiation timed out"); return Data() }
            if now >= nextIntroduction { nextIntroduction = now + 500; return introduction.bytes }
        }
        guard state == .ready else { return Data() }
        var output = Data()
        for index in pending.indices where retryAfter > 0 && pending[index].deadline <= now {
            guard pending[index].attempts < retries else { close("iPhone did not acknowledge car message (retry interval \(retryAfter) ms, limit \(retries))"); return Data() }
            pending[index].attempts += 1
            pending[index].deadline = now + retryAfter
            output.append(pending[index].packet.bytes)
        }
        return output
    }

    private var acknowledgement: AccessoryPacket {
        AccessoryPacket(control: 0x40, sequence: sequence, acknowledgement: received, session: 0)
    }

    private mutating func close(_ reason: String = "malformed accessory message") {
        endReason = reason
        state = .closed; incoming.removeAll(); controlBytes.removeAll(); pending.removeAll(); queued.removeAll()
    }
}
