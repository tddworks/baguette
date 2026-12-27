import Foundation
import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

@Suite("SimulatorDevice")
struct SimulatorDeviceTests {
    @Test func `should read a simulator's identity, kind and state as a device's`() {
        let device = SimulatorDevice(simulator(state: .booted))

        #expect(device.id == "SIM-1")
        #expect(device.name == "My iPhone")
        #expect(device.kind == DeviceKind(platform: .iOS, reality: .simulated, model: "iPhone 17 Pro", os: "iOS 26.4"))
        #expect(device.state == .ready)
    }

    @Test(arguments: [
        ("watchOS 12.0", DeviceKind.Platform.watchOS),
        ("tvOS 26.0", .tvOS),
        ("visionOS 26.0", .visionOS),
        ("xrOS 2.0", .visionOS),
    ])
    func `should read a simulator's platform from its runtime`(runtime: String, platform: DeviceKind.Platform) {
        #expect(SimulatorDevice(simulator(runtime: runtime)).kind.platform == platform)
    }

    @Test func `should name a simulator's OS by its runtime`() {
        #expect(SimulatorDevice(simulator(runtime: "iOS 18.2")).kind.os == "iOS 18.2")
    }

    @Test func `should name no OS for a simulator whose runtime the host didn't name`() {
        #expect(SimulatorDevice(simulator(runtime: "")).kind.os == nil)
    }

    @Test func `should read a simulator whose runtime the host didn't name as iOS`() {
        let device = SimulatorDevice(simulator(runtime: ""))

        #expect(device.kind.platform == .iOS)
    }

    @Test func `should play every input role on a screen with one HID, so a keystroke rides the services the gestures warmed`() throws {
        let sim = simulator(state: .booted)
        let made = HIDsMade()
        given(sim).input().willProduce { made.count += 1; return InputMocks() }
        let device = SimulatorDevice(sim)

        let screen = try device.input()
        _ = try screen.require(.touch)
        _ = try screen.require(.buttons)
        _ = try screen.require(.key)
        _ = try screen.require(.scroll)

        #expect(made.count == 1)
    }

    @Test func `should put several fingers down on the surface a finger goes down on`() throws {
        let sim = simulator(state: .booted)
        let made = HIDsMade()
        given(sim).input().willProduce { made.count += 1; return InputMocks() }
        let device = SimulatorDevice(sim)

        let screen = try device.input()
        let touch = try screen.require(.touch)
        let hand = try screen.require(.hand)

        #expect(made.count == 1)
        #expect(touch as AnyObject === hand as AnyObject)
    }

    @Test func `should register every simulator role as an ability`() {
        let device = SimulatorDevice(simulator())

        #expect(device.abilities.names == [
            "power", "screen", "touch", "hand", "buttons", "key", "scroll", "type", "displays", "hinge", "carPlay",
            "accessibility", "logs", "orientation", "statusBar", "interface", "location",
            "motion", "network", "inputSurface", "camera", "pasteboard", "apps", "notify", "defaults", "privacy", "photos", "shake",
            "watchPairing",
        ])
    }

    @Test(arguments: ["iOS 27.0", "iOS 27.2", "iOS 28.0"])
    func `should refuse a scroll by name when the simulator runs iOS 27 or later`(runtime: String) throws {
        let sim = simulator(state: .booted, runtime: runtime)
        let screen = InputMocks()
        given(screen.scroll).scroll(deltaX: .any, deltaY: .any).willReturn(true)
        given(sim).input().willReturn(screen)

        let ack = GestureDispatcher(input: try SimulatorDevice(sim).input())
            .dispatch(line: #"{"type":"scroll","deltaX":0,"deltaY":-10}"#)

        #expect(ack == #"{"ok":false,"error":"\#(sim.name) can't do scroll"}"#)
    }

    @Test(arguments: ["iOS 18.2", "iOS 26.4", ""])
    func `should take a scroll when the simulator runs an iOS before 27, or one the host didn't name`(runtime: String) {
        #expect(SimulatorDevice(simulator(runtime: runtime)).abilities.names.contains("scroll"))
    }

    @Test func `should register an Apple TV's remote and keyboard, and nothing to touch`() {
        let device = SimulatorDevice(simulator(runtime: "tvOS 27.2"))

        #expect(device.abilities.names == [
            "power", "screen", "buttons", "key", "type", "accessibility", "logs", "statusBar", "interface",
            "location", "motion", "network", "inputSurface", "camera", "pasteboard", "apps", "notify", "defaults", "privacy",
            "photos",
        ])
    }

    @Test func `should register a Vision Pro's Home, viewpoint and hands, and nothing to turn or type into`() {
        let device = SimulatorDevice(simulator(runtime: "visionOS 27.2"))

        #expect(device.abilities.names == [
            "power", "screen", "buttons", "viewpoint", "touch", "accessibility", "logs", "statusBar", "interface",
            "location", "motion", "network", "camera", "pasteboard", "apps", "notify", "defaults", "privacy",
            "photos",
        ])
    }

    @Test func `should press a Vision Pro's buttons on its headset`() throws {
        let sim = simulator(state: .booted, runtime: "visionOS 27.2")
        given(sim).visionProInput().willReturn(VisionProInput(over: connection()))

        let buttons = try SimulatorDevice(sim).input().require(.buttons)

        #expect(buttons.buttons.map(\.name) == ["home"])
    }

    @Test func `should touch a Vision Pro with its wearer's gaze and hands`() throws {
        let sim = simulator(state: .booted, runtime: "visionOS 27.2")
        let hands = MockTouch()
        given(sim).visionProInput().willReturn(VisionProInput(over: connection(), viewpoint: MockViewpoint(), hands: hands))

        #expect(try SimulatorDevice(sim).input().require(.touch) as? MockTouch === hands)
    }

    @Test func `should move a Vision Pro's viewpoint on its headset`() throws {
        let sim = simulator(state: .booted, runtime: "visionOS 27.2")
        let viewpoint = MockViewpoint()
        given(sim).visionProInput().willReturn(VisionProInput(over: connection(), viewpoint: viewpoint))

        #expect(try SimulatorDevice(sim).input().require(.viewpoint) as? MockViewpoint === viewpoint)
    }

    @Test func `should press an Apple TV's buttons on its Siri Remote`() throws {
        let sim = simulator(state: .booted, runtime: "tvOS 27.2")
        given(sim).appleTVInput().willReturn(AppleTVInput(over: connection()))

        let buttons = try SimulatorDevice(sim).input().require(.buttons)

        #expect(buttons.buttons.map(\.name) == ["home", "back", "select", "up", "down", "left", "right", "play-pause"])
    }

    @Test func `should make an Apple TV's remote and keyboard once, so both ride one connection`() throws {
        let sim = simulator(state: .booted, runtime: "tvOS 27.2")
        let made = HIDsMade()
        given(sim).appleTVInput().willProduce { made.count += 1; return AppleTVInput(over: connection()) }

        let input = try SimulatorDevice(sim).input()
        _ = try input.require(.buttons)
        _ = try input.require(.key)
        _ = try input.require(.typing)

        #expect(made.count == 1)
    }

    @Test func `should hand back the simulator's own role for an ability`() throws {
        let sim = simulator()
        let location = MockLocation()
        given(sim).location().willReturn(location)

        let found = try SimulatorDevice(sim).abilities.require(.location)

        #expect(found as AnyObject === location)
    }

    @Test func `should boot the simulator when it is turned on`() throws {
        let sim = simulator()
        given(sim).boot().willReturn()

        try SimulatorDevice(sim).abilities.require(.power).turnOn()

        verify(sim).boot().called(1)
    }

    @Test func `should shut the simulator down when it is turned off`() throws {
        let sim = simulator()
        given(sim).shutdown().willReturn()

        try SimulatorDevice(sim).abilities.require(.power).turnOff()

        verify(sim).shutdown().called(1)
    }
}

@Suite("SimulatorDevices")
struct SimulatorDevicesTests {
    @Test func `should list every simulator as a device`() {
        let simulators = MockSimulators()
        given(simulators).all.willReturn([simulator(udid: "A"), simulator(udid: "B")])

        #expect(SimulatorDevices(simulators).all.map(\.id) == ["A", "B"])
    }

    @Test func `should find a simulator by its udid as a device`() throws {
        let simulators = MockSimulators()
        given(simulators).find(udid: .value("A")).willReturn(simulator(udid: "A"))

        #expect(try SimulatorDevices(simulators).find(id: "A")?.id == "A")
    }

    @Test func `should find nothing when no simulator has the id`() throws {
        let simulators = MockSimulators()
        given(simulators).find(udid: .any).willReturn(nil)

        #expect(try SimulatorDevices(simulators).find(id: "NOPE") == nil)
    }
}

private func simulator(
    udid: String = "SIM-1", state: SimulatorState = .shutdown, runtime: String = "iOS 26.4"
) -> MockSimulator {
    let sim = MockSimulator()
    given(sim).udid.willReturn(udid)
    given(sim).name.willReturn("My iPhone")
    given(sim).state.willReturn(state)
    given(sim).runtime.willReturn(runtime)
    given(sim).deviceTypeName.willReturn("iPhone 17 Pro")
    return sim
}

private final class HIDsMade: @unchecked Sendable {
    var count = 0
}

/// A connection to a simulator no test reaches.
private func connection() -> IndigoConnection {
    IndigoConnection(udid: "TV-1", host: MockDeviceHost(), channel: MockIndigoChannel(), wait: { _ in })
}
