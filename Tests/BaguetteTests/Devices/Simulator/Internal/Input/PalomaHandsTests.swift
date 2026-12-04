import Foundation
import Testing
@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// The wearer's gaze and hands as Device Hub's visionOS plugin sends them
/// (`.manipulator`): a 0xC0-byte Indigo message on the guest's
/// `ManipulatorService`, target 302. Proven on visionOS 27.2: the left hand
/// fills the first slot and the right the second, and "touching" stays
/// clear — Device Hub never sets it, and setting it turns a drag into a long
/// press.
@Suite("PalomaHands")
struct PalomaHandsTests {
    private let frame = PalomaHands(
        gaze: GazeRay(origin: Vector3(x: 0.5, y: 0, z: 0), direction: Vector3(x: 0, y: 0.6, z: -0.8)),
        left: HeadsetHand(position: Vector3(x: -0.15, y: -0.25, z: -0.35), pinching: false),
        right: HeadsetHand(position: Vector3(x: 0.15, y: -0.25, z: -0.35), pinching: true))

    private func floats(_ bytes: [UInt8], at offset: Int, _ count: Int) -> [Float] {
        (0..<count).map { i in bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset + 4 * i, as: Float.self) } }
    }

    private func uint32(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }

    @Test func `should fill the whole Indigo message every builder allocates`() {
        #expect(frame.bytes(at: 0).count == 0xC0)
    }

    @Test func `should carry the Indigo header and address the headset's manipulator`() {
        let bytes = frame.bytes(at: 0x0102_0304_0506_0708)
        #expect(uint32(bytes, at: 0x18) == 0xA0)
        #expect(bytes[0x1C] == 1)
        #expect(uint32(bytes, at: 0x20) == 1)
        #expect(bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 0x24, as: UInt64.self) } == 0x0102_0304_0506_0708)
        #expect(uint32(bytes, at: 0x30) == 302)
    }

    @Test func `should say which hand pinches, the left first`() {
        let bytes = frame.bytes(at: 0)
        #expect(uint32(bytes, at: 0x34) == 3)
        #expect([bytes[0x38], bytes[0x39]] == [0, 2])
        #expect(uint32(bytes, at: 0x3B) == 3)
        #expect([bytes[0x3F], bytes[0x40]] == [1, 1])
    }

    @Test func `should never say a hand is touching`() {
        let both = PalomaHands(
            gaze: frame.gaze,
            left: HeadsetHand(position: .zero, pinching: true),
            right: HeadsetHand(position: .zero, pinching: true)).bytes(at: 0)
        #expect([both[0x3A], both[0x41], both[0x42]] == [0, 0, 0])
    }

    @Test func `should carry the gaze from where the wearer looks`() {
        let bytes = frame.bytes(at: 0)
        #expect(floats(bytes, at: 0x47, 3) == [0.5, 0, 0])
        #expect(floats(bytes, at: 0x57, 3) == [0, 0.6, -0.8])
    }

    @Test func `should carry each hand where it is, the left in the first slot and the right in the second`() {
        let bytes = frame.bytes(at: 0)
        #expect(floats(bytes, at: 0x67, 3) == [-0.15, -0.25, -0.35])
        #expect(floats(bytes, at: 0x77, 4) == [0, 0, 0, 1])
        #expect(floats(bytes, at: 0x87, 3) == [0.15, -0.25, -0.35])
        #expect(floats(bytes, at: 0x97, 4) == [0, 0, 0, 1])
    }

    @Test func `should leave every byte past the second hand clear`() {
        #expect(frame.bytes(at: 0)[0xA7...].allSatisfy { $0 == 0 })
    }
}

/// SimulatorKit has builders for most Indigo messages; the headset's pose
/// and hands it has none for, so baguette builds their bytes itself and the
/// channel only stamps and sends them.
@Suite("An Indigo message baguette builds")
struct HandBuiltIndigoMessageTests {
    private let hands = PalomaHands(
        gaze: GazeRay(origin: .zero, direction: Vector3(x: 0, y: 0, z: -1)),
        left: HeadsetHand(position: .zero, pinching: false),
        right: HeadsetHand(position: .zero, pinching: true))

    @Test func `should build the headset's hands from their own bytes`() {
        #expect(IndigoMessage.hands(hands).handBuilt?(42) == hands.bytes(at: 42))
    }

    @Test func `should build the headset's pose from its own bytes`() {
        let pose = PalomaPose(.identity)
        #expect(IndigoMessage.pose(pose).handBuilt?(42) == pose.bytes(at: 42))
    }

    @Test func `should leave a message SimulatorKit builds to SimulatorKit`() {
        #expect(IndigoMessage.button(code: 0, direction: 1, target: 0xC8).handBuilt == nil)
    }
}
