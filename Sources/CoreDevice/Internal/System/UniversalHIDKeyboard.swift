import BaguetteDeviceFamilies
import Foundation

extension HIDData {
    /// `KeyboardReport.update(with:)`, a mutating method: the report is `self`, the usage a one-byte struct.
    @_silgen_name("$s12UniversalHID14KeyboardReportV6update4withAA0C5UsageVSgAG_tF")
    mutating func keyboardUpdate(_ usage: UInt8) -> UInt16
    @_silgen_name("$s12UniversalHID14KeyboardReportV15remoteTimestamps6UInt64VSgvs")
    mutating func keyboardSetTimestamp(_ value: UInt64?)
}

/// A `KeyboardReport` of the keys that are down (HID usages of page 7, modifiers included), laid out by UniversalHID's own
/// initializer and setters exactly as `UniversalHIDReport` lays out a touch: it too wraps one `Data`, so a stand-in holding a
/// `Data` has its layout. An empty list is the report of every key up.
struct UniversalHIDKeyboardReport {
    private static let type = "$s12UniversalHID14KeyboardReportVN"
    private static let descriptor = "$s12UniversalHID14KeyboardReportVAA05EventD18DescriptorProtocolAAWP"
    private static let event = "$s12UniversalHID14KeyboardReportVAA05EventD8ProtocolAAWP"
    private var storage: HIDData

    /// Whether UniversalHID still has the shape this file assumes.
    static var isAvailable: Bool {
        guard let report = CoreDeviceFramework.symbol(type), CoreDeviceFramework.symbol(descriptor) != nil,
              CoreDeviceFramework.symbol(event) != nil else { return false }
        return CoreDeviceFramework.valueSize(report) == MemoryLayout<HIDData>.size
    }

    init(down usages: [UInt8]) {
        let words = newDigitizerReport(CoreDeviceFramework.symbol(Self.type)!,
                                       CoreDeviceFramework.symbol(Self.descriptor)!, CoreDeviceFramework.symbol(Self.event)!)
        // The initializer handed us a +1 report in the first two words.
        storage = unsafeBitCast((words.0, words.1), to: HIDData.self)
        for usage in usages { _ = storage.keyboardUpdate(usage) }
        storage.keyboardSetTimestamp(mach_absolute_time())
    }

    /// The report's two words, borrowed for the send.
    func withWords<R>(_ body: (UInt64, UInt64) -> R) -> R {
        withUnsafeBytes(of: storage) {
            body($0.load(fromByteOffset: 0, as: UInt64.self), $0.load(fromByteOffset: 8, as: UInt64.self))
        }
    }
}
