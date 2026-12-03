import Foundation

/// Several fingers at once — up to a hand's five — each from where it lands to where it
/// lifts, moving together over `duration` seconds. A three-finger swipe, a four-finger
/// spread: the gestures an app reads by how many fingers are down. A hand
/// plays it; a device without one refuses it by name.
public struct Fingers: Gesture, Equatable {
    public static let wireType = "fingers"
    /// A hand's fingers.
    public static let most = 5

    public let from: [Point]
    public let to: [Point]
    public let size: Size
    public let duration: Double

    public static func parse(_ dict: [String: Any]) throws -> Fingers {
        let from = try points(dict, "from"), to = try points(dict, "to")
        guard !from.isEmpty, from.count <= most else {
            throw GestureError.invalidValue("from", expected: "1 to \(most) points")
        }
        guard to.count == from.count else {
            throw GestureError.invalidValue("to", expected: "as many points as from")
        }
        return Fingers(
            from: from, to: to,
            size: try Field.requiredSize(dict),
            duration: Field.optionalDouble(dict, "duration", default: 0.5)
        )
    }

    /// `[{"x": …, "y": …}, …]`, in device points.
    private static func points(_ dict: [String: Any], _ key: String) throws -> [Point] {
        guard let list = dict[key] else { throw GestureError.missingField(key) }
        guard let entries = list as? [[String: Any]] else {
            throw GestureError.invalidValue(key, expected: "a list of {x, y}")
        }
        return try entries.map { entry in
            guard let x = (entry["x"] as? NSNumber)?.doubleValue, let y = (entry["y"] as? NSNumber)?.doubleValue else {
                throw GestureError.invalidValue(key, expected: "a list of {x, y}")
            }
            return Point(x: x, y: y)
        }
    }

    public static var ability: Ability<any Hand> { .hand }

    public func execute(on hand: any Hand) -> Bool {
        hand.fingers(from: from, to: to, size: size, duration: duration)
    }

    public init(from: [Point], to: [Point], size: Size, duration: Double) {
        self.from = from
        self.to = to
        self.size = size
        self.duration = duration
    }
}
