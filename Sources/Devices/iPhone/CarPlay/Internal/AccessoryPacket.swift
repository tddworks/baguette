import Foundation

/// One checksum-protected iAP2 link envelope. Empty acknowledgements have
/// only a header; data packets carry a separate payload checksum.
struct AccessoryPacket: Equatable, Sendable {
    let control: UInt8
    let sequence: UInt8
    let acknowledgement: UInt8
    let session: UInt8
    let payload: Data

    init(control: UInt8, sequence: UInt8, acknowledgement: UInt8, session: UInt8, payload: Data = Data()) {
        self.control = control; self.sequence = sequence
        self.acknowledgement = acknowledgement; self.session = session; self.payload = payload
    }

    var bytes: Data {
        precondition(payload.count <= 65_525)
        let length = 9 + payload.count + (payload.isEmpty ? 0 : 1)
        var header = Data([0xff, 0x5a]) + AccessoryWire.word(length)
        header.append(contentsOf: [control, sequence, acknowledgement, session])
        header.append(0 &- header.reduce(UInt8(0), &+))
        if !payload.isEmpty {
            header.append(payload)
            header.append(0 &- payload.reduce(UInt8(0), &+))
        }
        return header
    }

    init(bytes: Data) throws {
        let b = Array(bytes)
        guard b.count >= 9, b[0] == 0xff, b[1] == 0x5a,
              AccessoryWire.word(b, at: 2) == b.count,
              b.prefix(9).reduce(UInt8(0), &+) == 0,
              b.count == 9 || (b.count >= 11 && b.dropFirst(9).reduce(UInt8(0), &+) == 0)
        else { throw AccessoryWire.Invalid.envelope }
        self.init(control: b[4], sequence: b[5], acknowledgement: b[6], session: b[7],
                  payload: b.count == 9 ? Data() : Data(b[9..<(b.count - 1)]))
    }
}

enum AccessoryWire {
    enum Invalid: Error { case envelope, message }
    static func word(_ number: Int) -> Data {
        precondition((0...65_535).contains(number))
        return Data([UInt8(number >> 8), UInt8(number & 255)])
    }
    static func word(_ bytes: [UInt8], at offset: Int) -> Int {
        Int(bytes[offset]) << 8 | Int(bytes[offset + 1])
    }
}
