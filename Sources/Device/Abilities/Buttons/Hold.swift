import Foundation

/// How long a press is held. No duration is a short tap — 100 ms, long
/// enough for the device to register the press without crossing into a
/// long press; anything shorter than 20 ms is held 20 ms, so the press
/// doesn't underrun the device's input dispatch.
public struct Hold: Equatable, Sendable {
    public let seconds: Double

    public init(seconds: Double) {
        self.seconds = seconds
    }

    public static let tap = Hold(seconds: 0)

    public var microseconds: UInt32 {
        guard seconds > 0 else { return 100_000 }
        return UInt32(min(max(seconds * 1_000_000, 20_000), Double(UInt32.max)))
    }
}
