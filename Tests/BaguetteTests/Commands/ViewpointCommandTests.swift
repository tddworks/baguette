import Foundation
import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDevice

/// `baguette viewpoint` puts a Vision Pro wearer's head at a pose — Device
/// Hub's camera, from a script. Each run is its own process, with no memory
/// of the last pose, so the pose it takes is absolute.
@Suite("Viewpoint command")
struct ViewpointCommandTests {
    private func headset(_ viewpoint: MockViewpoint) -> any Devices {
        routeDevices(name: "Apple Vision Pro") { $0.register(.viewpoint) { viewpoint } }
    }

    @Test func `should put the head at the pose given and say where`() async throws {
        let viewpoint = MockViewpoint()
        given(viewpoint).place(.any).willReturn(true)

        let ran = try await run(
            try ViewpointCommand.parse(["--udid", "U", "--yaw", "30", "--pitch=-10", "--z", "0.5"]),
            on: headset(viewpoint))

        #expect(ran.exit == 0)
        #expect(ran.told == ["Apple Vision Pro looks from x 0.0 y 0.0 z 0.5, yaw 30.0° pitch -10.0°"])
        verify(viewpoint).place(.value(HeadPose(position: Vector3(x: 0, y: 0, z: 0.5), yaw: 30, pitch: -10)))
            .called(1)
    }

    @Test func `should return the head to the default view when no pose is given`() async throws {
        let viewpoint = MockViewpoint()
        given(viewpoint).place(.any).willReturn(true)

        let ran = try await run(try ViewpointCommand.parse(["--udid", "U"]), on: headset(viewpoint))

        #expect(ran.exit == 0)
        verify(viewpoint).place(.value(.identity)).called(1)
    }

    @Test func `should exit 1 when the device has no head to move`() async throws {
        let ran = try await run(try ViewpointCommand.parse(["--udid", "U"]), on: routeDevices())

        #expect(ran.exit == 1)
        #expect(ran.told == ["iPhone 17 can't do viewpoint"])
    }

    @Test func `should exit 1 when the headset was not told`() async throws {
        let viewpoint = MockViewpoint()
        given(viewpoint).place(.any).willReturn(false)

        let ran = try await run(try ViewpointCommand.parse(["--udid", "U"]), on: headset(viewpoint))

        #expect(ran.exit == 1)
        #expect(ran.told == ["viewpoint not sent to Apple Vision Pro"])
    }
}
