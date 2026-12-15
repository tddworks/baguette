import Foundation
import Mockable

/// CoreDevice's Universal HID capability: HID services on a phone, fed
/// reports. Decides nothing — when to open it, and when to try again, is
/// `CoreDeviceDigitizer`'s. The real one is `CoreDeviceUniversalHID`.
@Mockable
package protocol UniversalHID: Sendable {
    /// Whether this Xcode's UniversalHID still has the shape a touch
    /// report needs.
    var buildsTouchReports: Bool { get }

    /// Whether this Xcode's UniversalHID still has the shape a keyboard
    /// report needs.
    var buildsKeyboardReports: Bool { get }

    /// The capability opened on `phone` (CoreDevice's identifier, not the
    /// UDID); nil when CoreDevice doesn't list it. Blocks until CoreDevice
    /// answers.
    func open(on phone: UUID) throws -> OpenedCapability?

    /// Hand `report` to the phone's HID service `service`; true when
    /// CoreDevice took it.
    func send(_ report: DigitizerReport, to service: UInt32, through capability: OpenedCapability) -> Bool

    /// Hand the phone's HID service `service` a keyboard report of the keys
    /// down now — HID usages of page 7, modifiers included; none is every
    /// key up. True when CoreDevice took it.
    func send(keys usages: [UInt8], to service: UInt32, through capability: OpenedCapability) -> Bool
}
