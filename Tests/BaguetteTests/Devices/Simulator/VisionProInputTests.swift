import Foundation
import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

@Suite("A Vision Pro's buttons")
struct VisionProInputTests {
    /// The headset's button target, as Device Hub's visionOS plugin sends
    /// `IndigoHIDMessageForButton(0, 1|2, 0xC8)`. iOS's `0x33` takes
    /// visionOS's backboardd down.
    private let headset: UInt32 = 0xC8

    @Test func `should lay out only Home, in the toolbar`() {
        let (vision, _, _) = VisionRig.make()

        #expect(vision.buttons.buttons.map(\.name) == ["home"])
        #expect(vision.buttons.buttons.allSatisfy { $0.placement == .toolbar })
    }

    @Test func `should press Home as the button message on the headset's button target`() {
        let (vision, log, _) = VisionRig.make()

        #expect(vision.buttons.button(named: "home")?.press(holding: .tap) == true)
        #expect(log.steps == [
            .message(.button(code: 0, direction: 1, target: headset)), .wait(100_000),
            .message(.button(code: 0, direction: 2, target: headset)),
        ])
    }

    @Test func `should hold Home for the press's hold`() {
        let (vision, log, _) = VisionRig.make()

        _ = vision.buttons.button(named: "home")?.press(holding: Hold(seconds: 0.5))

        #expect(log.steps.contains(.wait(500_000)))
    }

    @Test func `should still release Home when its press was not delivered`() {
        let (vision, log, _) = VisionRig.make { message, _ in
            message == .button(code: 0, direction: 1, target: 0xC8) ? .undelivered : .delivered
        }

        #expect(vision.buttons.button(named: "home")?.press(holding: .tap) == false)
        #expect(log.messages.last == .button(code: 0, direction: 2, target: headset))
    }

    @Test func `should not release Home when its press could not be built`() {
        let (vision, log, _) = VisionRig.make { _, _ in .unbuilt }

        #expect(vision.buttons.button(named: "home")?.press(holding: .tap) == false)
        #expect(log.messages.count == 1)
    }

    @Test func `should press nothing when the simulator's HID client cannot be opened`() {
        let (vision, log, _) = VisionRig.make(connects: false)

        #expect(vision.buttons.button(named: "home")?.press(holding: .tap) == false)
        #expect(log.steps.isEmpty)
    }
}

private enum VisionRig {
    static func make(
        connects: Bool = true,
        answer: @escaping @Sendable (IndigoMessage, Int) -> IndigoDelivery = { _, _ in .delivered }
    ) -> (VisionProInput, Log, MockIndigoChannel) {
        let log = Log()
        let host = MockDeviceHost()
        given(host).resolveDevice(udid: .any).willReturn(NSObject())
        let channel = MockIndigoChannel()
        given(channel).connect(to: .any).willReturn(connects)
        given(channel).send(.any).willProduce { message in answer(message, log.record(message)) }
        let connection = IndigoConnection(udid: "vision", host: host, channel: channel, wait: { log.wait($0) })
        return (VisionProInput(over: connection), log, channel)
    }
}
