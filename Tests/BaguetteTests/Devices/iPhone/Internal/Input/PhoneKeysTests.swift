import BaguetteDevice
import Foundation
import Testing
@testable import Baguette
@testable import BaguetteDeviceFamilies

/// A phone's keys as the reports a hand on a keyboard makes, with the
/// keyboard recorded: what is down at each report, and when keys come up.
@Suite("PhoneKeys")
struct PhoneKeysTests {
    private final class Reports: HIDKeyboard, @unchecked Sendable {
        private let lock = NSLock()
        private var sent: [[UInt8]] = []
        var refusing = false
        var reports: [[UInt8]] { lock.withLock { sent } }
        func keys(_ usages: [UInt8]) -> Bool {
            lock.withLock { sent.append(usages) }
            return !refusing
        }
    }

    private let keyA = KeyboardKey.from(wireCode: "KeyA")!

    private func keys(_ reports: Reports) -> PhoneKeys { PhoneKeys(keyboard: reports, pause: { _ in }) }

    @Test func `should press the key and lift every key`() {
        let reports = Reports()

        #expect(keys(reports).key(keyA, modifiers: [], duration: 0))

        #expect(reports.reports == [[0x04], []])
    }

    @Test func `should hold each modifier in a report of its own before the key`() {
        let reports = Reports()

        #expect(keys(reports).key(keyA, modifiers: [.shift, .command], duration: 0))

        #expect(reports.reports == [[0xE1], [0xE1, 0xE3], [0xE1, 0xE3, 0x04], []])
    }

    @Test func `should lift every key even when the phone refused a report`() {
        let reports = Reports()
        reports.refusing = true

        #expect(!keys(reports).key(keyA, modifiers: [.shift], duration: 0))

        #expect(reports.reports.last == [])
    }

    @Test func `should hold the key for the duration asked, and at least a settle`() {
        let reports = Reports()
        let pauses = PauseLog()
        let keys = PhoneKeys(keyboard: reports, pause: pauses.note)

        _ = keys.key(keyA, modifiers: [], duration: 0)
        _ = keys.key(keyA, modifiers: [], duration: 0.5)

        #expect(pauses.seconds == [PhoneKeys.settle, 0.5])
    }

    @Test func `should refuse a key outside the keyboard page`() {
        let reports = Reports()
        let consumer = KeyboardKey(hidUsage: HIDUsage(page: 12, usage: 0xE9))

        #expect(!keys(reports).key(consumer, modifiers: [], duration: 0))
        #expect(!keys(reports).key(KeyboardKey(hidUsage: HIDUsage(page: 7, usage: 0x1E0)), modifiers: [], duration: 0))

        #expect(reports.reports.isEmpty)
    }

    private final class PauseLog: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [Double] = []
        var seconds: [Double] { lock.withLock { all } }
        @Sendable func note(_ seconds: Double) { lock.withLock { all.append(seconds) } }
    }
}
