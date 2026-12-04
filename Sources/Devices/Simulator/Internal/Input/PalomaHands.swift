import BaguetteDevice
import Foundation

/// One of a headset wearer's hands: where it is in the room, and whether it
/// pinches.
struct HeadsetHand: Equatable, Sendable {
    let position: Vector3
    let pinching: Bool
}

/// The wearer's gaze and hands as Device Hub's visionOS plugin sends them
/// (`.manipulator`, `IndigoHIDMessageForPalomaCollection`): a 0xC0-byte
/// Indigo message it fills by hand, on the guest's `ManipulatorService`.
/// Proven on visionOS 27.2: the left hand fills the first slot and the right
/// the second; "touching" stays clear, as Device Hub leaves it — set, it
/// turned a drag into a long press. See `docs/features/vision-pro/design.md`.
struct PalomaHands: Equatable, Sendable {
    /// The guest's `ManipulatorService`.
    static let target: UInt32 = 302

    let gaze: GazeRay
    let left: HeadsetHand
    let right: HeadsetHand

    /// The message, stamped `timestamp` in `mach_absolute_time` ticks.
    func bytes(at timestamp: UInt64) -> [UInt8] {
        PalomaMessage.bytes(target: Self.target, at: timestamp) { raw in
            raw.storeBytes(of: UInt32(3).littleEndian, toByteOffset: 0x34, as: UInt32.self)
            raw.storeBytes(of: UInt8(left.pinching ? 1 : 0), toByteOffset: 0x38, as: UInt8.self)
            raw.storeBytes(of: UInt8(2), toByteOffset: 0x39, as: UInt8.self)
            raw.storeBytes(of: UInt32(3).littleEndian, toByteOffset: 0x3B, as: UInt32.self)
            raw.storeBytes(of: UInt8(right.pinching ? 1 : 0), toByteOffset: 0x3F, as: UInt8.self)
            raw.storeBytes(of: UInt8(1), toByteOffset: 0x40, as: UInt8.self)
            PalomaMessage.store(gaze.origin, at: 0x47, in: raw)
            PalomaMessage.store(gaze.direction, at: 0x57, in: raw)
            PalomaMessage.store(left.position, at: 0x67, in: raw)
            PalomaMessage.store(Quaternion(x: 0, y: 0, z: 0, w: 1), at: 0x77, in: raw)
            PalomaMessage.store(right.position, at: 0x87, in: raw)
            PalomaMessage.store(Quaternion(x: 0, y: 0, z: 0, w: 1), at: 0x97, in: raw)
        }
    }
}

/// What every Paloma message shares: the 0xC0 bytes every Indigo builder
/// `calloc`s, its header, and little-endian floats wherever they fall.
enum PalomaMessage {
    static let size = 0xC0

    static func bytes(target: UInt32, at timestamp: UInt64, body: (UnsafeMutableRawBufferPointer) -> Void) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: size)
        bytes.withUnsafeMutableBytes { raw in
            raw.storeBytes(of: UInt32(0xA0).littleEndian, toByteOffset: 0x18, as: UInt32.self)
            raw.storeBytes(of: UInt8(1), toByteOffset: 0x1C, as: UInt8.self)
            raw.storeBytes(of: UInt32(1).littleEndian, toByteOffset: 0x20, as: UInt32.self)
            raw.storeBytes(of: timestamp.littleEndian, toByteOffset: 0x24, as: UInt64.self)
            raw.storeBytes(of: target.littleEndian, toByteOffset: 0x30, as: UInt32.self)
            body(raw)
        }
        return bytes
    }

    static func store(_ values: [Double], at offset: Int, in raw: UnsafeMutableRawBufferPointer) {
        for (index, value) in values.enumerated() {
            raw.storeBytes(of: Float(value).bitPattern.littleEndian, toByteOffset: offset + 4 * index, as: UInt32.self)
        }
    }

    static func store(_ v: Vector3, at offset: Int, in raw: UnsafeMutableRawBufferPointer) {
        store([v.x, v.y, v.z], at: offset, in: raw)
    }

    static func store(_ q: Quaternion, at offset: Int, in raw: UnsafeMutableRawBufferPointer) {
        store([q.x, q.y, q.z, q.w], at: offset, in: raw)
    }
}
