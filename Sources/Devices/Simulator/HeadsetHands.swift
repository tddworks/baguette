import BaguetteDevice
import Foundation

/// A Vision Pro's touch, played as Device Hub's Interact plays it: no
/// finger reaches its screen, so a tap is the wearer looking at the point
/// and pinching, a drag is the pinched right hand moving as far as the
/// finger did, and two fingers are both hands pinching — spread them and
/// the view zooms. The gaze stays where the pinch began; the content
/// follows the hand. Proven on visionOS 27.2; see
/// `docs/features/vision-pro/design.md`.
///
/// Gaze and hands go from wherever the head is now (`pose`), so a gesture
/// made after the camera moved still lands on what is under the point.
final class HeadsetHands: Touch, @unchecked Sendable {
    /// The headset's view as a pinhole camera: its focal length is this
    /// share of the view's width (measured on visionOS 27.2: 1,940 px on a
    /// 3,840 px frame).
    static let focalRatio = 0.505
    /// How far a hand moves for a point the finger moved — baguette's own
    /// gain, about the content following the pointer one to one.
    static let metresPerPoint = 0.0025
    /// Frames go a sixtieth of a second apart.
    static let frameInterval: UInt32 = 16_000
    /// Where the hands rest before the head, in metres along its own axes.
    static let rest = (across: 0.15, up: -0.25, ahead: 0.35)
    /// How long the gaze settles on a point before a pinch, in frames.
    static let lookFrames = 10
    /// The fewest frames a tap pinches — Device Hub's clicks pinch for one
    /// to three.
    static let shortestPinch = 2
    static let releaseFrames = 5

    private let connection: IndigoConnection
    private let pose: @Sendable () -> HeadPose
    private let lock = NSLock()
    private var held: Held?

    /// A pinch in progress: where it began and from where it is seen.
    private struct Held {
        let head: HeadPose
        let gaze: GazeRay
        /// Where each finger went down, the left hand's first.
        let starts: [Point]
        var fingers: [Point]
    }

    init(over connection: IndigoConnection, pose: @escaping @Sendable () -> HeadPose) {
        self.connection = connection
        self.pose = pose
    }

    // MARK: - one per device

    nonisolated(unsafe) private static var registry: [String: HeadsetHands] = [:]
    private static let registryLock = NSLock()

    /// The hands of the device `key` names, made over `connection` the first
    /// time and seeing from `viewpoint`'s head — one pair, so a pinch begun
    /// in one message is still held in the next.
    static func forDevice(
        _ key: String, over connection: @autoclosure () -> IndigoConnection, viewpoint: HeadsetViewpoint
    ) -> HeadsetHands {
        registryLock.withLock {
            if let known = registry[key] { return known }
            let made = HeadsetHands(over: connection(), pose: { viewpoint.pose })
            registry[key] = made
            return made
        }
    }

    // MARK: - Touch

    func tap(at point: Point, size: Size, duration: Double, edge: DeviceEdge?) -> Bool {
        let hold = Held(head: pose(), gaze: gaze(at: point, size: size), starts: [point], fingers: [point])
        let pinch = max(Self.shortestPinch, Int((duration * 60).rounded()))
        return connection.stream(
            Array(repeating: frame(hold, pinching: false), count: Self.lookFrames)
                + Array(repeating: frame(hold, pinching: true), count: pinch)
                + Array(repeating: frame(hold, pinching: false), count: Self.releaseFrames),
            every: Self.frameInterval)
    }

    func swipe(from start: Point, to end: Point, size: Size, duration: Double) -> Bool {
        guard touch1(phase: .down, at: start, size: size, edge: nil) else { return false }
        let steps = Self.steps(over: duration)
        for step in 1...steps {
            guard touch1(phase: .move, at: Self.between(start, end, Double(step) / Double(steps)), size: size, edge: nil)
            else { return false }
            connection.pause(Self.frameInterval)
        }
        return touch1(phase: .up, at: end, size: size, edge: nil)
    }

    func touch1(phase: GesturePhase, at point: Point, size: Size, edge: DeviceEdge?) -> Bool {
        move(phase, to: [point], size: size)
    }

    func touch2(phase: GesturePhase, first: Point, second: Point, size: Size) -> Bool {
        move(phase, to: [first, second], size: size)
    }

    func twoFingerPath(
        start1: Point, end1: Point, start2: Point, end2: Point, size: Size, duration: Double
    ) -> Bool {
        guard touch2(phase: .down, first: start1, second: start2, size: size) else { return false }
        let steps = Self.steps(over: duration)
        for step in 1...steps {
            let t = Double(step) / Double(steps)
            guard touch2(
                phase: .move, first: Self.between(start1, end1, t), second: Self.between(start2, end2, t), size: size)
            else { return false }
            connection.pause(Self.frameInterval)
        }
        return touch2(phase: .up, first: end1, second: end2, size: size)
    }

    // MARK: - a pinch held

    private func move(_ phase: GesturePhase, to fingers: [Point], size: Size) -> Bool {
        lock.withLock {
            switch phase {
            case .down:
                // The left hand is the finger further left.
                let ordered = fingers.count == 2 && fingers[1].x < fingers[0].x ? fingers.reversed() : fingers
                let centre = Point(
                    x: ordered.map(\.x).reduce(0, +) / Double(ordered.count),
                    y: ordered.map(\.y).reduce(0, +) / Double(ordered.count))
                let hold = Held(head: pose(), gaze: gaze(at: centre, size: size), starts: ordered, fingers: ordered)
                held = hold
                return connection.stream(
                    Array(repeating: frame(hold, pinching: false), count: Self.lookFrames)
                        + [frame(hold, pinching: true)],
                    every: Self.frameInterval)
            case .move:
                guard var hold = held, hold.starts.count == fingers.count else { return false }
                hold.fingers = Self.matched(fingers, to: hold.starts)
                held = hold
                return connection.stream([frame(hold, pinching: true)], every: Self.frameInterval)
            case .up:
                guard var hold = held, hold.starts.count == fingers.count else { return false }
                hold.fingers = Self.matched(fingers, to: hold.starts)
                held = nil
                return connection.stream(
                    [frame(hold, pinching: true)]
                        + Array(repeating: frame(hold, pinching: false), count: Self.releaseFrames - 2),
                    every: Self.frameInterval)
            }
        }
    }

    // MARK: - frames

    private func gaze(at point: Point, size: Size) -> GazeRay {
        pose().gaze(through: point, on: size, focalLength: Self.focalRatio * size.width)
    }

    /// One frame of `hold`: the gaze where it began, each hand moved as far
    /// as its finger, along the head's own right and up.
    private func frame(_ hold: Held, pinching: Bool) -> PalomaHands {
        func hand(_ side: Double, finger index: Int?) -> HeadsetHand {
            let moved = index.map { (hold.fingers[$0].x - hold.starts[$0].x, hold.fingers[$0].y - hold.starts[$0].y) }
                ?? (0, 0)
            return HeadsetHand(
                position: hold.head.point(
                    right: side * Self.rest.across + moved.0 * Self.metresPerPoint,
                    up: Self.rest.up - moved.1 * Self.metresPerPoint,
                    ahead: Self.rest.ahead),
                pinching: pinching && index != nil)
        }
        let two = hold.starts.count == 2
        return PalomaHands(
            gaze: hold.gaze,
            left: hand(-1, finger: two ? 0 : nil),
            right: hand(1, finger: two ? 1 : 0))
    }

    /// The fingers in the order they went down — left hand's first — when
    /// two arrive in the caller's order.
    private static func matched(_ fingers: [Point], to starts: [Point]) -> [Point] {
        guard fingers.count == 2 else { return fingers }
        func distance(_ a: Point, _ b: Point) -> Double { (a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y) }
        let kept = distance(fingers[0], starts[0]) + distance(fingers[1], starts[1])
        let swapped = distance(fingers[1], starts[0]) + distance(fingers[0], starts[1])
        return swapped < kept ? [fingers[1], fingers[0]] : fingers
    }

    private static func steps(over duration: Double) -> Int { max(1, Int((duration * 60).rounded())) }

    private static func between(_ a: Point, _ b: Point, _ t: Double) -> Point {
        Point(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
}
