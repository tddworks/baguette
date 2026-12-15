import Foundation
import Mockable

/// A keyboard baguette can feed directly — a physical phone's, reached
/// through CoreDevice. Each report is the keys down now (HID usages of page
/// 7, modifiers included); none is every key up.
@Mockable
protocol HIDKeyboard: Sendable {
    func keys(_ usages: [UInt8]) -> Bool
}
