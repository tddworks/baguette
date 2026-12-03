import Foundation

/// One digitizer touch as IOKit's events describe it: a parent — a finger, or
/// a hand holding several — and a finger child per contact, each with its own
/// index and identifier. Points are normalised 0–1. What `IOHIDDigitizerEvents`
/// builds; deciding its shape is this value's, building it is the system's.
struct DigitizerEvent: Equatable {
    struct Finger: Equatable {
        let index: UInt32
        let identifier: UInt32
        let at: CGPoint
    }

    let transducer: IOHIDDigitizerDispatch.Transducer
    /// The parent's identifier: its first finger's.
    let identifier: UInt32
    /// Where the parent is: the fingers' middle.
    let at: CGPoint
    let phase: IOHIDDigitizerDispatch.Phase
    let fingers: [Finger]

    /// The records the trackpad wrapper writes for it: the parent's and one
    /// per finger, each patched (`IOHIDDigitizerDispatch.patch`).
    var records: Int { fingers.count + 1 }

    /// Several fingers, in order; no touch when there are none or their
    /// identities don't pair up with them.
    init?(points: [CGPoint], identifiers: [UInt32], phase: IOHIDDigitizerDispatch.Phase) {
        guard !points.isEmpty, points.count == identifiers.count else { return nil }
        let count = CGFloat(points.count)
        transducer = .holding(fingers: points.count)
        identifier = identifiers[0]
        at = CGPoint(x: points.map(\.x).reduce(0, +) / count, y: points.map(\.y).reduce(0, +) / count)
        self.phase = phase
        fingers = zip(points, identifiers).enumerated().map { index, pair in
            Finger(index: UInt32(index), identifier: pair.1, at: pair.0)
        }
    }

    /// One finger — a tap's, a swipe's — under a finger parent at its point.
    init(point: CGPoint, identifier: UInt32, phase: IOHIDDigitizerDispatch.Phase) {
        self.init(points: [point], identifiers: [identifier], phase: phase)!
    }
}
