import Foundation

/// A drag across a headset's screen in one of Device Hub's camera modes —
/// `dx` / `dy` device points moved on a screen `width` × `height` — or a
/// reset. Every mode grabs the world: what is under the pointer follows it.
///
/// How far a drag goes is this type's alone. The gains are baguette's own,
/// not measured against Device Hub.
public struct ViewpointDrag: Gesture, Equatable {
    public static let wireType = "viewpoint"
    public static var ability: Ability<any Viewpoint> { .viewpoint }

    /// A drag across the whole screen turns the head this far, in degrees.
    static let lookDegrees: Double = 90
    /// A drag across the whole screen slides the head this far, in metres.
    static let panMetres: Double = 1
    /// A drag across the whole width circles the pivot this far; one down
    /// the whole height, half that.
    static let orbitDegrees: Double = 180
    /// A drag down the whole height steps the head this far, in metres.
    static let dollyMetres: Double = 2

    public let move: ViewpointMove

    public init(move: ViewpointMove) {
        self.move = move
    }

    public static func parse(_ dict: [String: Any]) throws -> ViewpointDrag {
        let mode = try Field.requiredString(dict, "move")
        if mode == "reset" { return ViewpointDrag(move: .reset) }
        guard ["look", "pan", "orbit", "dolly"].contains(mode) else {
            throw GestureError.invalidValue("move", expected: "look | pan | orbit | dolly | reset")
        }
        let size = try Field.requiredSize(dict)
        for (key, extent) in [("width", size.width), ("height", size.height)] where !(extent > 0) {
            throw GestureError.invalidValue(key, expected: "a positive number")
        }
        let across = try Field.requiredDouble(dict, "dx") / size.width
        let down = try Field.requiredDouble(dict, "dy") / size.height
        switch mode {
        case "look": return ViewpointDrag(move: .look(yaw: across * lookDegrees, pitch: down * lookDegrees))
        case "pan": return ViewpointDrag(move: .pan(right: -across * panMetres, up: down * panMetres))
        case "orbit":
            return ViewpointDrag(move: .orbit(yaw: -across * orbitDegrees, pitch: -down * orbitDegrees / 2))
        default: return ViewpointDrag(move: .dolly(forward: -down * dollyMetres))
        }
    }

    public func execute(on viewpoint: any Viewpoint) -> Bool {
        viewpoint.move(move)
    }
}
