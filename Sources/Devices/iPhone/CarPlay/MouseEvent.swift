import CoreGraphics

/// The Mac's mouse pressed, dragged or lifted at a point in global screen
/// points (top-left origin).
struct MouseEvent: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case down, drag, up }

    let kind: Kind
    let point: CGPoint

    init(_ kind: Kind, at point: CGPoint) {
        self.kind = kind
        self.point = point
    }
}
