import BaguetteDevice
import Foundation

/// The head pose as Device Hub's visionOS plugin sends it
/// (`IndigoHIDMessageForPalomaPose`): a 0xC0-byte Indigo message it fills by
/// hand, since SimulatorKit exports no builder for it, on the guest's
/// `PalomaPoseService`. The pose is absolute. See
/// `docs/features/vision-pro/design.md`.
struct PalomaPose: Equatable, Sendable {
    /// The guest's `PalomaPoseService`.
    static let target: UInt32 = 300
    /// What every Indigo builder `calloc`s.
    static let size = 0xC0

    let pose: HeadPose

    init(_ pose: HeadPose) {
        self.pose = pose
    }

    /// The message, stamped `timestamp` in `mach_absolute_time` ticks.
    func bytes(at timestamp: UInt64) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: Self.size)
        bytes.withUnsafeMutableBytes { raw in
            raw.storeBytes(of: UInt32(0xA0).littleEndian, toByteOffset: 0x18, as: UInt32.self)
            raw.storeBytes(of: UInt8(1), toByteOffset: 0x1C, as: UInt8.self)
            raw.storeBytes(of: UInt32(1).littleEndian, toByteOffset: 0x20, as: UInt32.self)
            raw.storeBytes(of: timestamp.littleEndian, toByteOffset: 0x24, as: UInt64.self)
            raw.storeBytes(of: Self.target.littleEndian, toByteOffset: 0x30, as: UInt32.self)
            let rotation = pose.rotation
            // An `REPoseF`: a position padded to 16 bytes at 0x54, then the rotation at 0x64.
            let fields = [
                (0x54, [pose.position.x, pose.position.y, pose.position.z]),
                (0x64, [rotation.x, rotation.y, rotation.z, rotation.w]),
            ]
            for (start, values) in fields {
                for (index, value) in values.enumerated() {
                    raw.storeBytes(
                        of: Float(value).bitPattern.littleEndian, toByteOffset: start + index * 4, as: UInt32.self)
                }
            }
        }
        return bytes
    }
}
