import Foundation
import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

@Suite("An Apple TV's Siri Remote and keyboard")
struct AppleTVInputTests {
    /// tvOS registers its remote's buttons service at 21 and its external
    /// keyboard at 100; nothing else.
    private let remote: UInt32 = 21
    private let keyboard: UInt32 = 100

    private func held(_ usage: HIDUsage, on target: UInt32, us: UInt32) -> [Step] {
        [.message(.usage(usage, operation: 1, target: target)), .wait(us),
         .message(.usage(usage, operation: 2, target: target))]
    }

    @Test func `should lay out the Siri Remote's buttons, in the order of the remote`() {
        let (tv, _, _) = TVRig.make()

        #expect(tv.remote.buttons.buttons.map(\.name)
            == ["home", "back", "select", "up", "down", "left", "right", "play-pause"])
        #expect(tv.remote.buttons.buttons.allSatisfy { $0.placement == .remote })
    }

    @Test(arguments: [
        ("home", UInt32(0x40)), ("back", 0x46), ("select", 0x41), ("up", 0x42), ("down", 0x43),
        ("left", 0x44), ("right", 0x45), ("play-pause", 0xCD),
    ])
    func `should press a remote button as its consumer usage on the remote's service`(name: String, usage: UInt32) {
        let (tv, log, _) = TVRig.make()

        #expect(tv.remote.buttons.button(named: name)?.press(holding: .tap) == true)
        #expect(log.steps == held(HIDUsage(page: 12, usage: usage), on: remote, us: 100_000))
    }

    @Test func `should hold a remote button for the press's hold`() {
        let (tv, log, _) = TVRig.make()

        _ = tv.remote.buttons.button(named: "select")?.press(holding: Hold(seconds: 0.5))

        #expect(log.steps == held(HIDUsage(page: 12, usage: 0x41), on: remote, us: 500_000))
    }

    @Test func `should still release a remote button whose press was not delivered`() {
        let (tv, log, _) = TVRig.make { message, _ in
            message == .usage(HIDUsage(page: 12, usage: 0x41), operation: 1, target: 21) ? .undelivered : .delivered
        }

        #expect(tv.remote.buttons.button(named: "select")?.press(holding: .tap) == false)
        #expect(log.messages.last == .usage(HIDUsage(page: 12, usage: 0x41), operation: 2, target: remote))
    }

    @Test func `should not release a remote button whose press could not be built`() {
        let (tv, log, _) = TVRig.make { _, _ in .unbuilt }

        #expect(tv.remote.buttons.button(named: "select")?.press(holding: .tap) == false)
        #expect(log.messages.count == 1)
    }

    @Test func `should press a key on the external keyboard's service`() throws {
        let (tv, log, _) = TVRig.make()
        let enter = try #require(KeyboardKey.from(wireCode: "Enter"))

        #expect(tv.keyboard.key(enter, modifiers: [], duration: 0))
        #expect(log.steps == held(enter.hidUsage, on: keyboard, us: 100_000))
    }

    @Test func `should wrap a key in its modifiers on the external keyboard's service`() throws {
        let (tv, log, _) = TVRig.make()
        let a = try #require(KeyboardKey.from(wireCode: "KeyA"))

        #expect(tv.keyboard.key(a, modifiers: [.shift], duration: 0.03))
        #expect(log.messages == [
            .usage(KeyModifier.shift.hidUsage, operation: 1, target: keyboard),
            .usage(a.hidUsage, operation: 1, target: keyboard),
            .usage(a.hidUsage, operation: 2, target: keyboard),
            .usage(KeyModifier.shift.hidUsage, operation: 2, target: keyboard),
        ])
    }

    @Test func `should open the simulator's HID client once for the remote and the keyboard`() throws {
        let (tv, _, channel) = TVRig.make()

        _ = tv.remote.buttons.button(named: "select")?.press(holding: .tap)
        _ = tv.keyboard.key(try #require(KeyboardKey.from(wireCode: "Enter")), modifiers: [], duration: 0)

        verify(channel).connect(to: .any).called(1)
    }

    @Test func `should press nothing when the simulator's HID client cannot be opened`() throws {
        let (tv, log, _) = TVRig.make(connects: false)

        #expect(tv.remote.buttons.button(named: "select")?.press(holding: .tap) == false)
        #expect(!tv.keyboard.key(try #require(KeyboardKey.from(wireCode: "Enter")), modifiers: [], duration: 0))
        #expect(log.steps.isEmpty)
    }
}

private enum TVRig {
    static func make(
        connects: Bool = true,
        answer: @escaping @Sendable (IndigoMessage, Int) -> IndigoDelivery = { _, _ in .delivered }
    ) -> (AppleTVInput, Log, MockIndigoChannel) {
        let log = Log()
        let host = MockDeviceHost()
        given(host).resolveDevice(udid: .any).willReturn(NSObject())
        let channel = MockIndigoChannel()
        given(channel).connect(to: .any).willReturn(connects)
        given(channel).send(.any).willProduce { message in answer(message, log.record(message)) }
        let connection = IndigoConnection(udid: "tv", host: host, channel: channel, wait: { log.wait($0) })
        return (AppleTVInput(over: connection), log, channel)
    }
}
