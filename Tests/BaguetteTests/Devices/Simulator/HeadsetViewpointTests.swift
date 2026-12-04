import Foundation
import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// A Vision Pro's viewpoint: Device Hub's camera, sent as a whole head pose
/// each time on the headset's pose service. The headset can't be asked where
/// the head is, so the viewpoint remembers the last pose it placed.
@Suite("A Vision Pro's viewpoint")
struct HeadsetViewpointTests {

    @Test func `should move the head from the default view at first`() {
        let (viewpoint, log) = ViewpointRig.make()

        #expect(viewpoint.move(.dolly(forward: 1)))
        #expect(log.messages == [.pose(PalomaPose(HeadPose.identity.dollied(forward: 1)))])
    }

    @Test func `should move the head on from the last pose it placed`() {
        let (viewpoint, log) = ViewpointRig.make()

        _ = viewpoint.move(.look(yaw: 10, pitch: 0))
        _ = viewpoint.move(.look(yaw: 20, pitch: 5))

        #expect(log.messages.last == .pose(PalomaPose(HeadPose(position: .zero, yaw: 30, pitch: 5))))
    }

    @Test func `should put the head where it is told, wherever it was`() {
        let (viewpoint, log) = ViewpointRig.make()
        let there = HeadPose(position: Vector3(x: 0, y: 0, z: 0.5), yaw: 30, pitch: 0)

        _ = viewpoint.move(.look(yaw: 90, pitch: 0))
        #expect(viewpoint.place(there))
        _ = viewpoint.move(.dolly(forward: 0))

        #expect(log.messages.suffix(2) == [.pose(PalomaPose(there)), .pose(PalomaPose(there))])
    }

    @Test func `should keep the last pose the headset was told when a move does not reach it`() {
        let (viewpoint, log) = ViewpointRig.make { _, index in index == 1 ? .undelivered : .delivered }

        _ = viewpoint.move(.look(yaw: 10, pitch: 0))
        #expect(viewpoint.move(.look(yaw: 20, pitch: 0)) == false)
        _ = viewpoint.move(.look(yaw: 5, pitch: 0))

        #expect(log.messages.last == .pose(PalomaPose(HeadPose(position: .zero, yaw: 15, pitch: 0))))
    }

    @Test func `should say where the head is once it has moved`() {
        let (viewpoint, _) = ViewpointRig.make()

        #expect(viewpoint.pose == .identity)
        _ = viewpoint.move(.look(yaw: 10, pitch: 0))

        #expect(viewpoint.pose == HeadPose(position: .zero, yaw: 10, pitch: 0))
    }

    @Test func `should share one pair of hands per device so a pinch outlives the message that began it`() {
        let viewpoint = HeadsetViewpoint(over: ViewpointRig.connection())
        let first = HeadsetHands.forDevice("hands-vision", over: ViewpointRig.connection(), viewpoint: viewpoint)
        let again = HeadsetHands.forDevice("hands-vision", over: ViewpointRig.connection(), viewpoint: viewpoint)

        #expect(first === again)
    }

    @Test func `should offer a Vision Pro's hands beside its viewpoint`() {
        let connection = ViewpointRig.connection()
        let viewpoint = HeadsetViewpoint(over: connection)
        let hands = HeadsetHands(over: connection, pose: { .identity })

        #expect(VisionProInput(over: connection, viewpoint: viewpoint, hands: hands).hands as? HeadsetHands === hands)
    }

    @Test func `should move nothing when the simulator's HID client cannot be opened`() {
        let (viewpoint, log) = ViewpointRig.make(connects: false)

        #expect(viewpoint.move(.reset) == false)
        #expect(log.steps.isEmpty)
    }

    @Test func `should share one viewpoint per device so a pose outlives the request that placed it`() {
        let first = HeadsetViewpoint.forDevice("shared-vision", over: ViewpointRig.connection())
        let again = HeadsetViewpoint.forDevice("shared-vision", over: ViewpointRig.connection())
        let other = HeadsetViewpoint.forDevice("other-vision", over: ViewpointRig.connection())

        #expect(first === again)
        #expect(first !== other)
    }

    @Test func `should offer a Vision Pro's viewpoint beside its buttons`() {
        let connection = ViewpointRig.connection()
        let viewpoint = HeadsetViewpoint(over: connection)

        #expect(VisionProInput(over: connection, viewpoint: viewpoint).viewpoint as? HeadsetViewpoint === viewpoint)
    }
}

private enum ViewpointRig {
    static func make(
        connects: Bool = true,
        answer: @escaping @Sendable (IndigoMessage, Int) -> IndigoDelivery = { _, _ in .delivered }
    ) -> (HeadsetViewpoint, Log) {
        let log = Log()
        let channel = MockIndigoChannel()
        given(channel).connect(to: .any).willReturn(connects)
        given(channel).send(.any).willProduce { message in answer(message, log.record(message)) }
        return (HeadsetViewpoint(over: connection(channel: channel, log: log)), log)
    }

    static func connection(channel: MockIndigoChannel = MockIndigoChannel(), log: Log = Log()) -> IndigoConnection {
        let host = MockDeviceHost()
        given(host).resolveDevice(udid: .any).willReturn(NSObject())
        return IndigoConnection(udid: "vision", host: host, channel: channel, wait: { log.wait($0) })
    }
}
