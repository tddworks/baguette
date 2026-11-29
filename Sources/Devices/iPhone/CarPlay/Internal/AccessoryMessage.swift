import Foundation

/// An iAP2 control-session message; parameter order and duplicate identifiers
/// are meaningful (for example multiple transport components).
struct AccessoryMessage: Equatable, Sendable {
    struct Parameter: Equatable, Sendable {
        let id: UInt16
        let value: Data

        static func decode(_ data: Data) throws -> [Parameter] {
            let b = Array(data)
            var fields: [Parameter] = []
            var offset = 0
            while offset < b.count {
                guard b.count - offset >= 4 else { throw AccessoryWire.Invalid.message }
                let length = AccessoryWire.word(b, at: offset)
                guard length >= 4, length <= b.count - offset else { throw AccessoryWire.Invalid.message }
                fields.append(Parameter(id: UInt16(AccessoryWire.word(b, at: offset + 2)),
                                                    value: Data(b[(offset + 4)..<(offset + length)])))
                offset += length
            }
            return fields
        }
        var bytes: Data { AccessoryWire.word(value.count + 4) + AccessoryWire.word(Int(id)) + value }
    }
    let id: UInt16
    let parameters: [Parameter]

    init(id: UInt16, parameters: [Parameter] = []) { self.id = id; self.parameters = parameters }

    var bytes: Data {
        let body = parameters.reduce(into: Data()) { $0.append($1.bytes) }
        return Data([0x40, 0x40]) + AccessoryWire.word(body.count + 6) + AccessoryWire.word(Int(id)) + body
    }

    init(bytes: Data) throws {
        let b = Array(bytes)
        guard b.count >= 6, b[0] == 0x40, b[1] == 0x40,
              AccessoryWire.word(b, at: 2) == b.count else { throw AccessoryWire.Invalid.message }
        let fields = try Parameter.decode(Data(b.dropFirst(6)))
        self.init(id: UInt16(AccessoryWire.word(b, at: 4)), parameters: fields)
    }
}
