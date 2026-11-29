import CoreGraphics

/// A window on this Mac, as the window server lists it. `frame` is in
/// global screen points, top-left origin — the space mouse events use.
struct HostWindow: Equatable, Sendable {
    let number: UInt32
    let owner: String
    let title: String
    let frame: CGRect
}
