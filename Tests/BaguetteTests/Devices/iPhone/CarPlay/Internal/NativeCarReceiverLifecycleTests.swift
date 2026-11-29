import BaguetteDevice
import Foundation
import CryptoKit
import IOSurface
import Mockable
import Testing
@testable import BaguetteDeviceFamilies

@Suite("NativeCarReceiver lifecycle")
struct NativeCarReceiverLifecycleTests {
    @Test func `should show no car picture when its control connection ends`() throws {
        let fixture = try Fixture()
        try fixture.start()
        fixture.connect()
        try fixture.picture()
        #expect(fixture.car.hasPicture)
        fixture.state.ended?()
        fixture.car.controlQueue.sync {}
        #expect(!fixture.car.hasPicture)
        #expect(fixture.car.size == nil)
    }

    @Test func `should ignore the old car's picture when the receiving session restarts`() throws {
        let fixture = try Fixture()
        try fixture.start()
        try fixture.car.video(.configuration(Data([1])))
        let oldDelivery = try #require(fixture.state.deliver)
        fixture.car.stop()
        try fixture.start()
        oldDelivery(fixture.surface)
        #expect(!fixture.car.hasPicture)
    }

    @Test func `should refuse a finger when the car's input channel has not connected`() throws {
        let fixture = try Fixture()
        try fixture.start()
        fixture.connect()
        try fixture.picture()
        #expect(!fixture.car.report([Contact(x: 0.5, y: 0.5)], touching: true, edge: nil))
    }

    @Test func `should keep the car's picture while another viewer still watches`() throws {
        let fixture = try Fixture(), firstFrames = Frames(), secondFrames = Frames()
        let first = fixture.car.screen(), second = fixture.car.screen()
        try first.start { firstFrames.show($0) }
        try fixture.picture()
        try second.start { secondFrames.show($0) }
        #expect(firstFrames.count == 1)
        #expect(secondFrames.count == 1)
        #expect(fixture.car.size == Size(width: 4, height: 4))
        first.stop()
        #expect(fixture.car.hasPicture)
        second.stop()
        #expect(!fixture.car.hasPicture)
    }

    @Test func `should keep showing the car when an attached receiver is attached again`() throws {
        let fixture = try Fixture(), frames = Frames()
        let view = fixture.car.screen()
        try view.start { frames.show($0) }
        try fixture.picture()
        try fixture.car.attach()
        fixture.state.deliver?(fixture.surface)
        #expect(frames.count == 2)
        view.stop()
    }

    @Test func `should withdraw the old car picture when a new control connection begins`() throws {
        let fixture = try Fixture()
        try fixture.start()
        fixture.connect()
        try fixture.picture()
        fixture.connect()
        #expect(!fixture.car.hasPicture)
    }

    @Test func `should show no car picture when its accessory cable disconnects`() throws {
        let fixture = try Fixture()
        try fixture.start()
        try fixture.picture()
        fixture.state.faultLock.withLock { fixture.state.cableFailed = true }
        let deadline = ProcessInfo.processInfo.systemUptime + 1
        while fixture.car.lastFailure == nil, ProcessInfo.processInfo.systemUptime < deadline {
            Thread.sleep(forTimeInterval: 0.001)
        }
        #expect(fixture.car.lastFailure != nil)
        #expect(!fixture.car.hasPicture)
    }

    @Test func `should attach the car when the iPhone authenticates and starts its screen`() throws {
        let fixture = try Fixture(bootstrap: true)
        fixture.state.image = fixture.surface
        fixture.state.onInvitation = { [weak car = fixture.car, state = fixture.state] in
            guard let car else { return }
            try? car.video(.configuration(Data([1])))
            if let image = state.image { state.deliver?(image) }
        }
        try fixture.car.attach()
        #expect(fixture.car.hasPicture)
        #expect(fixture.car.size == Size(width: 4, height: 4))
    }

    private final class State: @unchecked Sendable {
        let faultLock = NSLock()
        var cableFailed = false
        var cablePackets: [Data] = []
        var onInvitation: (@Sendable () -> Void)?
        var image: IOSurface?
        var accepted: (@Sendable (any CarSocket) -> Void)?
        var ended: (@Sendable () -> Void)?
        var deliver: (@Sendable (IOSurface) -> Void)?
    }
    private final class Frames: @unchecked Sendable {
        private let lock = NSLock()
        private var frames = 0
        var count: Int { lock.withLock { frames } }
        func show(_ surface: IOSurface) { lock.withLock { frames += 1 } }
    }
    private final class Fixture {
        let state: State
        let car: NativeCarReceiver
        let socket: MockCarSocket
        let surface = IOSurface(properties: [.width: 4, .height: 4, .bytesPerElement: 4, .pixelFormat: 0x4247_5241])!
        init(bootstrap: Bool = false) throws {
            let state = State(), listener = MockCarListener(), decoder = MockH264Decoder(), cable = MockAccessoryBytes()
            self.state = state
            if bootstrap {
                let available = AccessoryMessage.Parameter(id: 0, value: AccessoryMessage.Parameter(id: 0, value: Data([1])).bytes)
                state.cablePackets = [
                    AccessoryPacket(control: 0xc0, sequence: 20, acknowledgement: 99, session: 0,
                        payload: Data([1, 4, 0xff, 0xff, 0, 0, 0, 0, 0, 0, 10, 0, 2])).bytes,
                    AccessoryPacket(control: 0x40, sequence: 21, acknowledgement: 99, session: 10,
                        payload: AccessoryMessage(id: 0xaa02, parameters: [.init(id: 0, value: Data(repeating: 1, count: 32))]).bytes).bytes,
                    AccessoryPacket(control: 0x40, sequence: 22, acknowledgement: 100, session: 10,
                        payload: AccessoryMessage(id: 0xaa05).bytes).bytes,
                    AccessoryPacket(control: 0x40, sequence: 23, acknowledgement: 104, session: 10,
                        payload: AccessoryMessage(id: 0x4300, parameters: [available]).bytes).bytes,
                ]
            }
            socket = MockCarSocket()
            given(socket).peer.willReturn("127.0.0.1")
            given(socket).start(onBytes: .any, onEnd: .any).willProduce { _, ended in state.ended = ended }
            given(socket).close().willReturn(())
            given(listener).start(address: .any, onConnection: .any).willProduce { _, accepted in state.accepted = accepted; return 3000 }
            given(listener).stop().willReturn(())
            given(decoder).configure(description: .any, onFrame: .any).willProduce { _, frame in state.deliver = frame }
            given(decoder).stop().willReturn(())
            given(cable).open(phone: .any).willReturn(())
            given(cable).send(.any).willProduce { bytes in
                if let packet = try? AccessoryPacket(bytes: bytes),
                   let message = try? AccessoryMessage(bytes: packet.payload), message.id == 0x4301 {
                    state.onInvitation?()
                }
            }
            given(cable).receive(timeout: .any).willProduce { _ in
                Thread.sleep(forTimeInterval: 0.001)
                if state.faultLock.withLock({ state.cableFailed }) { throw POSIXError(.ENOTCONN) }
                return state.faultLock.withLock { state.cablePackets.isEmpty ? nil : state.cablePackets.removeFirst() }
            }
            given(cable).close().willReturn(())
            car = try NativeCarReceiver(phone: "phone", identity: AccessoryIdentity(
                privateKey: P256.Signing.PrivateKey().derRepresentation, certificate: Data([1])), network: ("127.0.0.1", "car"),
                listener: listener, decoder: decoder, cable: cable)
        }
        deinit { car.stop() }
        func start() throws { try car.start { _ in } }
        func connect() { state.accepted?(socket); car.controlQueue.sync {} }
        func picture() throws { try car.video(.configuration(Data([1]))); state.deliver?(surface) }
    }
}
