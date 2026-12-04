import Foundation
import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// A Vision Pro's touch: no finger reaches its screen, so a tap is the
/// wearer looking at the point and pinching, and a drag is a pinched hand
/// moving — as Device Hub's Interact sends them, proven on visionOS 27.2.
@Suite("A Vision Pro's hands")
struct HeadsetHandsTests {
    private let screen = Size(width: 1920, height: 1080)
    private var f: Double { HeadsetHands.focalRatio * 1920 }

    // MARK: - tap

    @Test func `should tap by looking at the point, pinching briefly and letting go`() {
        let (hands, log) = HandsRig.make()

        #expect(hands.tap(at: Point(x: 1200, y: 400), size: screen, duration: 0, edge: nil))

        let frames = log.hands
        #expect(frames.map(\.right.pinching) == Array(repeating: false, count: 10) + [true, true] + Array(repeating: false, count: 5))
        #expect(frames.allSatisfy { $0.gaze == HeadPose.identity.gaze(through: Point(x: 1200, y: 400), on: screen, focalLength: f) })
        #expect(frames.allSatisfy { !$0.left.pinching })
    }

    @Test func `should hold the pinch for the tap's duration`() {
        let (hands, log) = HandsRig.make()

        _ = hands.tap(at: Point(x: 960, y: 540), size: screen, duration: 0.5, edge: nil)

        #expect(log.hands.filter(\.right.pinching).count == 30)
    }

    @Test func `should send the frames a sixtieth of a second apart`() {
        let (hands, log) = HandsRig.make()

        _ = hands.tap(at: Point(x: 960, y: 540), size: screen, duration: 0, edge: nil)

        #expect(log.waits == Array(repeating: HeadsetHands.frameInterval, count: 16))
    }

    @Test func `should hold the hands before the head, the right one to its right`() {
        let (hands, log) = HandsRig.make()

        _ = hands.tap(at: Point(x: 960, y: 540), size: screen, duration: 0, edge: nil)

        #expect(log.hands.first?.right.position == HeadPose.identity.point(right: 0.15, up: -0.25, ahead: 0.35))
        #expect(log.hands.first?.left.position == HeadPose.identity.point(right: -0.15, up: -0.25, ahead: 0.35))
    }

    @Test func `should look and hold the hands from where the head is when it has moved`() {
        let turned = HeadPose(position: Vector3(x: 0, y: 0, z: 1), yaw: 30, pitch: 0)
        let (hands, log) = HandsRig.make(pose: turned)

        _ = hands.tap(at: Point(x: 100, y: 100), size: screen, duration: 0, edge: nil)

        #expect(log.hands.first?.gaze == turned.gaze(through: Point(x: 100, y: 100), on: screen, focalLength: f))
        #expect(log.hands.first?.right.position == turned.point(right: 0.15, up: -0.25, ahead: 0.35))
    }

    @Test func `should tap nothing when the simulator's HID client cannot be opened`() {
        let (hands, log) = HandsRig.make(connects: false)

        #expect(hands.tap(at: Point(x: 960, y: 540), size: screen, duration: 0, edge: nil) == false)
        #expect(log.steps.isEmpty)
    }

    // MARK: - one finger

    @Test func `should pinch where the finger goes down and keep looking there`() {
        let (hands, log) = HandsRig.make()

        #expect(hands.touch1(phase: .down, at: Point(x: 600, y: 300), size: screen, edge: nil))

        let gaze = HeadPose.identity.gaze(through: Point(x: 600, y: 300), on: screen, focalLength: f)
        #expect(log.hands.map(\.right.pinching) == Array(repeating: false, count: 10) + [true])
        #expect(log.hands.allSatisfy { $0.gaze == gaze })
    }

    @Test func `should drag by moving the pinched hand as far as the finger moved`() {
        let (hands, log) = HandsRig.make()

        _ = hands.touch1(phase: .down, at: Point(x: 600, y: 300), size: screen, edge: nil)
        _ = hands.touch1(phase: .move, at: Point(x: 640, y: 260), size: screen, edge: nil)

        let moved = log.hands.last!
        let g = HeadsetHands.metresPerPoint
        #expect(moved.right.pinching)
        #expect(moved.gaze == HeadPose.identity.gaze(through: Point(x: 600, y: 300), on: screen, focalLength: f))
        #expect(close(moved.right.position, HeadPose.identity.point(right: 0.15 + 40 * g, up: -0.25 + 40 * g, ahead: 0.35)))
    }

    @Test func `should let go where the finger lifts`() {
        let (hands, log) = HandsRig.make()

        _ = hands.touch1(phase: .down, at: Point(x: 600, y: 300), size: screen, edge: nil)
        _ = hands.touch1(phase: .up, at: Point(x: 600, y: 340), size: screen, edge: nil)

        let tail = log.hands.suffix(4)
        #expect(tail.map(\.right.pinching) == [true, false, false, false])
        let g = HeadsetHands.metresPerPoint
        #expect(tail.allSatisfy { close($0.right.position, HeadPose.identity.point(right: 0.15, up: -0.25 - 40 * g, ahead: 0.35)) })
    }

    @Test func `should refuse to move a finger that never went down`() {
        let (hands, log) = HandsRig.make()

        #expect(hands.touch1(phase: .move, at: Point(x: 1, y: 1), size: screen, edge: nil) == false)
        #expect(hands.touch1(phase: .up, at: Point(x: 1, y: 1), size: screen, edge: nil) == false)
        #expect(log.steps.isEmpty)
    }

    @Test func `should swipe as a pinch dragged from start to end`() {
        let (hands, log) = HandsRig.make()

        #expect(hands.swipe(from: Point(x: 960, y: 700), to: Point(x: 960, y: 300), size: screen, duration: 0.25))

        let pinched = log.hands.filter(\.right.pinching)
        #expect(pinched.count == 1 + 15 + 1)
        let g = HeadsetHands.metresPerPoint
        #expect(close(pinched.last!.right.position, HeadPose.identity.point(right: 0.15, up: -0.25 + 400 * g, ahead: 0.35)))
        #expect(log.hands.last?.right.pinching == false)
    }

    // MARK: - two fingers

    @Test func `should pinch with both hands where two fingers go down, looking between them`() {
        let (hands, log) = HandsRig.make()

        #expect(hands.touch2(phase: .down, first: Point(x: 1000, y: 500), second: Point(x: 900, y: 600), size: screen))

        let down = log.hands.last!
        #expect(down.left.pinching && down.right.pinching)
        #expect(down.gaze == HeadPose.identity.gaze(through: Point(x: 950, y: 550), on: screen, focalLength: f))
    }

    @Test func `should spread the hands as the fingers spread`() {
        let (hands, log) = HandsRig.make()

        _ = hands.touch2(phase: .down, first: Point(x: 900, y: 540), second: Point(x: 1020, y: 540), size: screen)
        _ = hands.touch2(phase: .move, first: Point(x: 800, y: 540), second: Point(x: 1120, y: 540), size: screen)

        let g = HeadsetHands.metresPerPoint
        let spread = log.hands.last!
        // The finger further left is the left hand.
        #expect(close(spread.left.position, HeadPose.identity.point(right: -0.15 - 100 * g, up: -0.25, ahead: 0.35)))
        #expect(close(spread.right.position, HeadPose.identity.point(right: 0.15 + 100 * g, up: -0.25, ahead: 0.35)))
    }

    @Test func `should let both hands go when the fingers lift`() {
        let (hands, log) = HandsRig.make()

        _ = hands.touch2(phase: .down, first: Point(x: 900, y: 540), second: Point(x: 1020, y: 540), size: screen)
        _ = hands.touch2(phase: .up, first: Point(x: 900, y: 540), second: Point(x: 1020, y: 540), size: screen)

        #expect(log.hands.last.map { !$0.left.pinching && !$0.right.pinching } == true)
    }

    @Test func `should pinch-zoom as two pinched hands following their fingers`() {
        let (hands, log) = HandsRig.make()

        #expect(hands.twoFingerPath(
            start1: Point(x: 900, y: 540), end1: Point(x: 800, y: 540),
            start2: Point(x: 1020, y: 540), end2: Point(x: 1120, y: 540),
            size: screen, duration: 0.5))

        let both = log.hands.filter { $0.left.pinching && $0.right.pinching }
        #expect(both.count == 1 + 30 + 1)
        let g = HeadsetHands.metresPerPoint
        #expect(close(both.last!.right.position, HeadPose.identity.point(right: 0.15 + 100 * g, up: -0.25, ahead: 0.35)))
    }
}

private func close(_ a: Vector3, _ b: Vector3) -> Bool {
    abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9 && abs(a.z - b.z) < 1e-9
}

private extension Log {
    var hands: [PalomaHands] { messages.compactMap { if case .hands(let h) = $0 { h } else { nil } } }
    var waits: [UInt32] { steps.compactMap { if case .wait(let us) = $0 { us } else { nil } } }
}

private enum HandsRig {
    static func make(connects: Bool = true, pose: HeadPose = .identity) -> (HeadsetHands, Log) {
        let log = Log()
        let host = MockDeviceHost()
        given(host).resolveDevice(udid: .any).willReturn(NSObject())
        let channel = MockIndigoChannel()
        given(channel).connect(to: .any).willReturn(connects)
        given(channel).send(.any).willProduce { message in _ = log.record(message); return .delivered }
        let connection = IndigoConnection(udid: "vision", host: host, channel: channel, wait: { log.wait($0) })
        return (HeadsetHands(over: connection, pose: { pose }), log)
    }
}
