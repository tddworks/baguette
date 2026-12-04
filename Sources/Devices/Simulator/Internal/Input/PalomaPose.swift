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
    static let size = PalomaMessage.size

    let pose: HeadPose

    init(_ pose: HeadPose) {
        self.pose = pose
    }

    /// The message, stamped `timestamp` in `mach_absolute_time` ticks.
    func bytes(at timestamp: UInt64) -> [UInt8] {
        PalomaMessage.bytes(target: Self.target, at: timestamp) { raw in
            // An `REPoseF`: a position padded to 16 bytes at 0x54, then the rotation at 0x64.
            PalomaMessage.store(pose.position, at: 0x54, in: raw)
            PalomaMessage.store(pose.rotation, at: 0x64, in: raw)
        }
    }
}
