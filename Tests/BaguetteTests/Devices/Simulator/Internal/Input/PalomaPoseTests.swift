import Foundation
import Testing
@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// The head pose as Device Hub's visionOS plugin sends it: a 0xC0-byte
/// Indigo message it fills by hand (SimulatorKit has no builder), on the
/// guest's `PalomaPoseService`, target 300. Layout read out of
/// `IndigoHIDMessageForPalomaPose` and proven on visionOS 27.2.
@Suite("PalomaPose")
struct PalomaPoseTests {
    private let pose = HeadPose(position: Vector3(x: 1, y: -2, z: 0.5), yaw: 30, pitch: 0)

    private func float(_ bytes: [UInt8], at offset: Int) -> Float {
        bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: Float.self) }
    }

    private func uint32(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }

    @Test func `should fill the whole Indigo message every builder allocates`() {
        #expect(PalomaPose(pose).bytes(at: 0).count == 0xC0)
    }

    @Test func `should carry the Indigo header every message shares`() {
        let bytes = PalomaPose(pose).bytes(at: 0x1122_3344_5566_7788)
        #expect(uint32(bytes, at: 0x18) == 0xA0)
        #expect(bytes[0x1C] == 1)
        #expect(uint32(bytes, at: 0x20) == 1)
        #expect(bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 0x24, as: UInt64.self) } == 0x1122_3344_5566_7788)
    }

    @Test func `should address the headset's pose service`() {
        #expect(uint32(PalomaPose(pose).bytes(at: 0), at: 0x30) == 300)
    }

    @Test func `should carry the head's position in metres`() {
        let bytes = PalomaPose(pose).bytes(at: 0)
        #expect([float(bytes, at: 0x54), float(bytes, at: 0x58), float(bytes, at: 0x5C)] == [1, -2, 0.5])
    }

    @Test func `should carry the head's rotation as x y z w`() {
        let bytes = PalomaPose(pose).bytes(at: 0)
        let rotation = pose.rotation
        #expect(
            [float(bytes, at: 0x64), float(bytes, at: 0x68), float(bytes, at: 0x6C), float(bytes, at: 0x70)]
                == [Float(rotation.x), Float(rotation.y), Float(rotation.z), Float(rotation.w)])
    }

    @Test func `should leave every other byte clear`() {
        var bytes = PalomaPose(pose).bytes(at: 0xFFFF_FFFF_FFFF_FFFF)
        for range in [0x18..<0x20, 0x20..<0x2C, 0x30..<0x34, 0x54..<0x74] {
            bytes.replaceSubrange(range, with: repeatElement(0, count: range.count))
        }
        #expect(bytes.allSatisfy { $0 == 0 })
    }
}
