import BaguetteDevice
import Foundation

/// The car a simulator's CarPlay is drawn on.
///
/// Every iPhone profile declares two external screens: `TVOut`
/// (`external-0`) and `Wireless` (typed `CarPlay`). The car is the **TVOut**
/// one. The guest's backboardd decides what TVOut is when it is plugged in,
/// by reading the file in `SIMULATOR_EXTENDED_DISPLAY_PROPERTIES`: with
/// `stark` set it becomes a car display, otherwise a plain TV out. The
/// `Wireless` screen always connects as AirPlay. See
/// docs/features/carplay/design.md.
struct CarDisplay: Equatable, Sendable {
    let screenId: UInt32
    let size: Size

    /// The device's TVOut screen as a car, if it has one.
    static func among(_ screens: [ConnectedScreenRecord]) -> CarDisplay? {
        screens.first { $0.screenType == .tvOut }
            .map { CarDisplay(screenId: $0.screenId, size: $0.size) }
    }

    /// What the guest reads to make TVOut a touch-screen car of this size.
    func description() throws -> Data {
        let properties: NSDictionary = [
            "stark": true,
            "hasTouchScreen": true,
            "width": Int(size.width),
            "height": Int(size.height),
        ]
        return try PropertyListSerialization.data(fromPropertyList: properties, format: .xml, options: 0)
    }

    /// Where every simulator process's `SIMULATOR_EXTENDED_DISPLAY_PROPERTIES`
    /// points, under the device's data directory.
    static func descriptionFile(inDeviceData data: URL) -> URL {
        data.appendingPathComponent("Library/Application Support/Simulator/extended_display.plist")
    }
}
