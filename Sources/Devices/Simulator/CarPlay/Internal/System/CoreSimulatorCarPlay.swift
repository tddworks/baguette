import BaguetteDevice
import Foundation
import ObjectiveC

/// The CoreSimulator half of `SimulatorCarConnection`: a `SimDevice`'s own
/// CarPlay session, its data directory, and a screen's power state.
enum CoreSimulatorCarPlay {
    private static let enableSelector = NSSelectorFromString("enableCarPlay:error:")

    static func supportsSession(_ device: NSObject) -> Bool {
        device.responds(to: enableSelector)
    }

    /// `-[SimDevice enableCarPlay:error:]`: YES launches the guest's CarPlay
    /// app and connects its session; NO ends it.
    static func setSession(_ device: NSObject, active: Bool) throws {
        guard let imp = device.method(for: enableSelector) else {
            throw CarConnectionError.unavailable("SimDevice has no enableCarPlay:error:")
        }
        typealias Enable = @convention(c) (
            AnyObject, Selector, Bool, AutoreleasingUnsafeMutablePointer<NSError?>
        ) -> Bool
        var error: NSError?
        guard unsafeBitCast(imp, to: Enable.self)(device, enableSelector, active, &error) else {
            throw CarConnectionError.unavailable(
                "enableCarPlay(\(active)) failed: \(error?.localizedDescription ?? "no error given")")
        }
    }

    /// The device's `data` directory — the guest's `/`.
    static func dataDirectory(_ device: NSObject) -> URL? {
        switch device.value(forKey: "dataPath") {
        case let url as URL: return url
        case let path as String: return URL(fileURLWithPath: path)
        default: return nil
        }
    }

    /// Whether the screen is switched on, from its `screenProperties`.
    static func isPowered(_ device: NSObject, screenID: UInt32) -> Bool {
        let selector = NSSelectorFromString("powerState")
        guard let properties = try? SimulatorKitScreenOrientation.properties(device: device, screenID: screenID),
            properties.responds(to: selector), let imp = properties.method(for: selector)
        else { return false }
        typealias Read = @convention(c) (AnyObject, Selector) -> Int
        return unsafeBitCast(imp, to: Read.self)(properties, selector) != 0
    }
}

enum CarConnectionError: Error, Equatable, LocalizedError {
    case unavailable(String)

    var errorDescription: String? {
        switch self {
        case .unavailable(let reason): return reason
        }
    }
}
