import Foundation
import Testing
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

@Suite("ButtonUsage")
struct ButtonUsageTests {

    @Test func `should give an iPhone's body buttons the usages its chrome declares`() {
        #expect(ButtonUsage.iOS == [
            ButtonUsage(name: "power", usage: HIDUsage(page: 12, usage: 0x30)),
            ButtonUsage(name: "volume-up", usage: HIDUsage(page: 12, usage: 0xE9)),
            ButtonUsage(name: "volume-down", usage: HIDUsage(page: 12, usage: 0xEA)),
            ButtonUsage(name: "action", usage: HIDUsage(page: 11, usage: 45)),
        ])
    }

    @Test func `should give a watch's crown and side buttons the usages its chrome declares`() {
        #expect(ButtonUsage.watchOS == [
            ButtonUsage(name: "digital-crown", usage: HIDUsage(page: 12, usage: 64)),
            ButtonUsage(name: "side-button", usage: HIDUsage(page: 12, usage: 149)),
            ButtonUsage(name: "left-side-button", usage: HIDUsage(page: 0xFF01, usage: 512)),
        ])
    }

    @Test func `should give iPhone Duo's body buttons the keys Device Hub sends`() {
        #expect(ButtonUsage.deviceHub == [
            ButtonUsage(name: "power", usage: HIDUsage(page: 12, usage: 0x30)),
            ButtonUsage(name: "volume-up", usage: HIDUsage(page: 12, usage: 0xE9)),
            ButtonUsage(name: "volume-down", usage: HIDUsage(page: 12, usage: 0xEA)),
            ButtonUsage(name: "action", usage: HIDUsage(page: 0xFF00, usage: 0x66)),
        ])
    }

    @Test(arguments: [
        (DeviceKind.Platform.iOS, ButtonUsage.iOS),
        (.watchOS, ButtonUsage.watchOS),
        (.visionOS, ButtonUsage.iOS),
    ])
    func `should give a simulator the body buttons of its platform`(
        platform: DeviceKind.Platform, usages: [ButtonUsage]
    ) {
        #expect(ButtonUsage.onBody(of: platform) == usages)
    }
}
