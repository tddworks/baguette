import Foundation

/// The screen a car tells the phone it has: its pixels, how wide it is, and
/// the inset that keeps CarPlay's controls clear of rounded corners (the
/// wallpaper still fills them). The phone draws CarPlay at exactly this size.
public struct CarScreen: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let physicalWidthMm: Int
    public let safeInset: Int

    public init(width: Int, height: Int, physicalWidthMm: Int, safeInset: Int = 0) {
        self.width = width
        self.height = height
        self.physicalWidthMm = physicalWidthMm
        self.safeInset = safeInset
    }

    /// Whether a phone can be told about it: a size a touch report can
    /// carry, a real width, and an inset that leaves a screen inside it.
    public var isDescribable: Bool {
        (1...65_535).contains(width) && (1...65_535).contains(height) && physicalWidthMm > 0
            && (0..<(min(width, height) + 1) / 2).contains(safeInset)
    }

    /// The screen a car has unless asked for another: 720p, square corners.
    public static let standard = CarScreen(width: 1280, height: 720, physicalWidthMm: 200)
}

/// A car asked for a screen it cannot have.
public enum CarScreenError: Error, Equatable, LocalizedError {
    /// The car's screen is its own — a simulator's TVOut, Apple's CarPlay
    /// Simulator window — so it cannot tell the phone it is another shape.
    case fixed(CarScreen)

    public var errorDescription: String? {
        switch self {
        case .fixed(let screen):
            "This car's screen is its own and cannot be \(screen.width)×\(screen.height); choose Baguette's own CarPlay receiver on a physical iPhone"
        }
    }
}
