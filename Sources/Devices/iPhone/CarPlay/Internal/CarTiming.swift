import Foundation

/// CarPlay's RTCP-style NTP exchange. The I/O layer supplies the timestamp;
/// packet construction and the epoch conversion stay deterministic.
enum CarTiming {
    static func request(timestamp: Data) -> Data {
        precondition(timestamp.count == 8)
        var packet = Data(count: 32)
        packet[0] = 0x80; packet[1] = 210; packet[3] = 7
        packet.replaceSubrange(24..<32, with: timestamp)
        return packet
    }
    static func answer(_ packet: Data, timestamp: Data) -> Data? {
        guard packet.count >= 32, timestamp.count == 8 else { return nil }
        let bytes = Array(packet)
        guard bytes[0] & 0xc0 == 0x80, bytes[1] == 210 else { return nil }
        var reply = Data(count: 32)
        reply[0] = 0x80; reply[1] = 211; reply[3] = 7
        reply.replaceSubrange(8..<16, with: bytes[24..<32])
        reply.replaceSubrange(16..<24, with: timestamp)
        reply.replaceSubrange(24..<32, with: timestamp)
        return reply
    }
    static func timestamp(unix: TimeInterval) -> Data {
        let seconds = unix + 2_208_988_800
        let stamp = UInt64(seconds) << 32 | UInt64((seconds - floor(seconds)) * 4_294_967_296)
        return Data((0..<8).reversed().map { UInt8(truncatingIfNeeded: stamp >> ($0 * 8)) })
    }
}
