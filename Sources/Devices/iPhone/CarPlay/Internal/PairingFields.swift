import Foundation

/// HAP's byte-sized type/length fields. A 255-byte field can continue in the
/// next entry; duplicate complete fields are ambiguous and are refused.
enum PairingFields {
    enum Invalid: Error { case truncated, duplicate }
    static func encode(_ fields: [UInt8: Data]) -> Data {
        var output = Data()
        for type in fields.keys.sorted() {
            let value = fields[type]!
            var offset = 0
            repeat {
                let size = min(255, value.count - offset)
                output.append(contentsOf: [type, UInt8(size)])
                output.append(value.dropFirst(offset).prefix(size)); offset += size
            } while offset < value.count
        }
        return output
    }
    static func decode(_ data: Data) throws -> [UInt8: Data] {
        let bytes = Array(data)
        var result: [UInt8: Data] = [:]
        var offset = 0
        var previous: UInt8?
        var previousSize = 0
        while offset < bytes.count {
            guard offset + 2 <= bytes.count else { throw Invalid.truncated }
            let type = bytes[offset], size = Int(bytes[offset + 1]); offset += 2
            guard size <= bytes.count - offset else { throw Invalid.truncated }
            if result[type] != nil, previous != type || previousSize != 255 { throw Invalid.duplicate }
            result[type, default: Data()].append(contentsOf: bytes[offset..<(offset + size)])
            offset += size; previous = type; previousSize = size
        }
        return result
    }
}
