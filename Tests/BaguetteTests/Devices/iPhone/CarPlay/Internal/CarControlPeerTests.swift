import BaguetteDevice
import CryptoKit
import Foundation
import Mockable
import Testing
import WebRTCKit
@testable import BaguetteDeviceFamilies

@Suite("CarControlPeer")
struct CarControlPeerTests {
    @Test func `should describe Baguette's car when the iPhone asks about the receiver`() throws {
        let fixture = try Fixture()
        fixture.request("GET", "/info")
        let body = try fixture.body()
        let description = try #require(PropertyListSerialization.propertyList(from: body, format: nil) as? [String: Any])
        #expect(description["name"] as? String == "Baguette")
        #expect((description["displays"] as? [[String: Any]])?.first?["widthPixels"] as? Int == 1280)
    }

    @Test func `should refuse the car's streams when the iPhone has not proved its pairing identity`() throws {
        let fixture = try Fixture()
        fixture.request("SETUP", "rtsp://car/session")
        #expect(String(data: fixture.state.output, encoding: .utf8)?.contains("470 Connection Authorization Required") == true)
    }

    @Test func `should offer the car's event and timing streams when a paired iPhone starts CarPlay`() throws {
        let fixture = try Fixture()
        var phone = try fixture.pair()
        let body = try PropertyListSerialization.data(fromPropertyList: ["timingPort": 7001], format: .binary, options: 0)
        fixture.request("SETUP", "rtsp://car/session", body: body, cipher: &phone)
        let response = try phone.open(fixture.state.output)
        let parsed = try #require(CarControlRequests().reading(response).first)
        let offer = try #require(PropertyListSerialization.propertyList(from: parsed.body, format: nil) as? [String: Any])
        #expect(offer["eventPort"] as? Int == 3000)
        #expect(offer["timingPort"] as? Int == 3001)
    }

    @Test func `should offer only the car's screen when the iPhone requests video`() throws {
        let fixture = try Fixture()
        var phone = try fixture.pair()
        let body = try PropertyListSerialization.data(fromPropertyList: ["streams": [["type": 110, "streamConnectionID": 123]]], format: .binary, options: 0)
        fixture.request("SETUP", "rtsp://car/session", body: body, cipher: &phone)
        let parsed = try #require(CarControlRequests().reading(phone.open(fixture.state.output)).first)
        let offer = try #require(PropertyListSerialization.propertyList(from: parsed.body, format: nil) as? [String: Any])
        let streams = try #require(offer["streams"] as? [[String: Any]])
        #expect(streams.count == 1)
        #expect(streams[0]["type"] as? Int == 110)
        #expect(streams[0]["dataPort"] as? Int == 3000)
    }

    @Test func `should begin pairing when an iPhone introduces itself to the car`() throws {
        let fixture = try Fixture()
        fixture.request("POST", "/pair-setup", body: PairingFields.encode([6: Data([1])]))
        let reply = try PairingFields.decode(fixture.body())
        #expect(reply[6] == Data([2]))
        #expect(reply[3]?.count == 384)
    }

    @Test func `should authenticate the car's session when a paired iPhone challenges its accessory identity`() throws {
        let fixture = try Fixture()
        var phone = try fixture.pair()
        let ephemeral = Curve25519.KeyAgreement.PrivateKey()
        fixture.request("POST", "/auth-setup", body: Data([1]) + ephemeral.publicKey.rawRepresentation, cipher: &phone)
        let response = try #require(CarControlRequests().reading(phone.open(fixture.state.output)).first)
        #expect(response.path == "200")
        #expect(response.body.count == 105)
    }

    @Test func `should keep the car's session alive when a paired iPhone checks it`() throws {
        let fixture = try Fixture()
        fixture.request("OPTIONS", "*")
        #expect(try CarControlRequests().reading(fixture.state.output).first?.path == "200")
        var phone = try fixture.pair()
        for path in ["/feedback", "/command"] {
            fixture.request("POST", path, body: Data(), cipher: &phone)
            #expect(try CarControlRequests().reading(phone.open(fixture.state.output)).first?.path == "200")
        }
        for method in ["RECORD", "TEARDOWN"] {
            fixture.request(method, "rtsp://car/session", body: Data(), cipher: &phone)
            #expect(try CarControlRequests().reading(phone.open(fixture.state.output)).first?.path == "200")
        }
    }

    @Test func `should stop answering the car when the iPhone closes or corrupts control`() throws {
        for corrupt in [false, true] {
            let fixture = try Fixture()
            if corrupt { fixture.state.input?(Data("invalid\r\n\r\n".utf8)) }
            else { fixture.state.ended?() }
            fixture.receiver.controlQueue.sync {}
            fixture.state.output = Data()
            fixture.request("GET", "/info")
            #expect(fixture.state.output.isEmpty)
        }
    }

    @Test func `should deliver an encrypted finger report when the car's event channel is connected`() throws {
        let fixture = try Fixture()
        var phone = try fixture.pair()
        fixture.request("SETUP", "rtsp://car/session", body: try fixture.plist(["timingPort": 7001]), cipher: &phone)
        _ = try phone.open(fixture.state.output)
        let channel = try fixture.accept()
        let shared = try #require(fixture.shared)
        var events = try CarControlCipher(
            readKey: CarPairingCrypto.derive(shared, salt: "Events-Salt", info: "Events-Write-Encryption-Key"),
            writeKey: CarPairingCrypto.derive(shared, salt: "Events-Salt", info: "Events-Read-Encryption-Key"))
        let report = Data([0, 1, 0x80, 2, 0xb4, 0, 1, 0, 0, 0, 0, 0])
        #expect(fixture.receiver.controlQueue.sync { fixture.peer.touch(report) })
        let request = try #require(CarControlRequests().reading(events.open(channel.output)).first)
        let command = try #require(PropertyListSerialization.propertyList(from: request.body, format: nil) as? [String: Any])
        #expect(command["type"] as? String == "hidSendReport")
        #expect(command["hidReport"] as? Data == report)
        channel.output = Data()
        channel.input?(try events.seal(Data("HTTP/1.1 200 OK\r\nContent-Length: 0\r\n\r\n".utf8)))
        fixture.receiver.controlQueue.sync {}
        #expect(channel.output.isEmpty)
        channel.input?(try events.seal(Data("POST /command HTTP/1.1\r\nContent-Length: 0\r\n\r\n".utf8)))
        fixture.receiver.controlQueue.sync {}
        #expect(try CarControlRequests().reading(events.open(channel.output)).first?.path == "200")
        let stamp = Data([1, 2, 3, 4, 5, 6, 7, 8])
        fixture.state.datagram?(CarTiming.request(timestamp: stamp), DatagramAddress(ip: [127, 0, 0, 1], port: 7001))
        let reply = try #require(fixture.state.lock.withLock { fixture.state.sentDatagrams.first { $0.count == 32 && $0[1] == 211 } })
        #expect(reply[8..<16] == stamp)
        channel.input?(Data([0, 0]) + Data(count: 16)); fixture.receiver.controlQueue.sync {}
        #expect(!fixture.receiver.controlQueue.sync { fixture.peer.touch(report) })
    }

    @Test func `should decode the car's screen when the paired iPhone sends authenticated video`() throws {
        let fixture = try Fixture()
        var phone = try fixture.pair()
        fixture.request("SETUP", "rtsp://car/session", body: try fixture.plist(["streams": [["type": 110, "streamConnectionID": 123]]]), cipher: &phone)
        _ = try phone.open(fixture.state.output)
        let channel = try fixture.accept()
        let record = Data([1, 66, 0, 30, 255, 225, 0, 2, 0x67, 1, 1, 0, 2, 0x68, 2])
        var header = Data(count: 128); header[0] = UInt8(record.count); header[4] = 1
        channel.input?(header + record); fixture.receiver.controlQueue.sync {}
        #expect(fixture.state.configuration == record)
        let picture = Data([0, 0, 0, 2, 0x65, 1])
        let key = CarPairingCrypto.derive(try #require(fixture.shared), salt: "DataStream-Salt123", info: "DataStream-Output-Encryption-Key")
        header = Data(count: 128); header[0] = UInt8(picture.count + 16)
        let box = try ChaChaPoly.seal(picture, using: SymmetricKey(data: key), nonce: CarControlCipher.nonce(0), authenticating: header)
        channel.input?(header + box.ciphertext + box.tag); fixture.receiver.controlQueue.sync {}
        #expect(fixture.state.decoded == picture)
        channel.input?(header + Data(count: picture.count + 16)); fixture.receiver.controlQueue.sync {}
        #expect(!fixture.receiver.controlQueue.sync { fixture.peer.touch(Data(count: 12)) })
    }

    private final class State: @unchecked Sendable {
        var input: (@Sendable (Data) -> Void)?
        var output = Data()
        var ended: (@Sendable () -> Void)?
        var accepts: [@Sendable (any CarSocket) -> Void] = []
        var datagram: (@Sendable (Data, DatagramAddress) -> Void)?
        let lock = NSLock()
        var sentDatagrams: [Data] = []
        var configuration: Data?
        var decoded: Data?
    }
    private final class Fixture {
        let state: State
        let receiver: NativeCarReceiver
        let peer: CarControlPeer
        let phoneKey: Curve25519.Signing.PrivateKey
        var shared: Data?
        init() throws {
            let state = State(), phoneKey = Curve25519.Signing.PrivateKey()
            self.state = state; self.phoneKey = phoneKey
            let socket = Self.socket(state), listener = MockCarListener(), datagrams = MockDatagrams(), decoder = MockH264Decoder()
            given(listener).start(address: .any, onConnection: .any).willProduce { _, accept in state.accepts.append(accept); return 3000 }
            given(listener).stop().willReturn(())
            given(datagrams).addresses.willReturn([DatagramAddress(ip: [127, 0, 0, 1], port: 3001)])
            given(datagrams).onReceive(.any).willProduce { state.datagram = $0 }
            given(datagrams).send(.any, to: .any).willProduce { bytes, _ in state.lock.withLock { state.sentDatagrams.append(bytes) } }
            given(datagrams).close().willReturn(())
            given(decoder).configure(description: .any, onFrame: .any).willProduce { record, _ in state.configuration = record }
            given(decoder).decode(.any).willProduce { state.decoded = $0 }
            given(decoder).stop().willReturn(())
            receiver = try NativeCarReceiver(phone: "phone", identity: AccessoryIdentity(
                privateKey: P256.Signing.PrivateKey().derRepresentation, certificate: Data([1])),
                network: ("127.0.0.1", "car"), listener: listener, decoder: decoder, cable: MockAccessoryBytes(),
                makeListener: { listener }, makeDatagrams: { datagrams })
            receiver.pairedPhones = ["phone": phoneKey.publicKey.rawRepresentation]
            peer = CarControlPeer(socket: socket, receiver: receiver)
            peer.start()
        }
        deinit { receiver.controlQueue.sync { peer.stop() } }
        func request(_ method: String, _ path: String, body: Data = Data()) {
            let wire = Data("\(method) \(path) RTSP/1.0\r\nCSeq: 1\r\nContent-Length: \(body.count)\r\n\r\n".utf8) + body
            state.input?(wire); receiver.controlQueue.sync {}
        }
        func request(_ method: String, _ path: String, body: Data, cipher: inout CarControlCipher) {
            let wire = Data("\(method) \(path) RTSP/1.0\r\nCSeq: 2\r\nContent-Length: \(body.count)\r\n\r\n".utf8) + body
            state.input?(try! cipher.seal(wire)); receiver.controlQueue.sync {}
        }
        static func socket(_ state: State) -> MockCarSocket {
            let socket = MockCarSocket()
            given(socket).peer.willReturn("127.0.0.1")
            given(socket).start(onBytes: .any, onEnd: .any).willProduce { input, ended in state.input = input; state.ended = ended }
            given(socket).send(.any).willProduce { state.output = $0 }
            given(socket).close().willReturn(())
            return socket
        }
        func accept() throws -> State {
            let channel = State()
            let accept = try #require(state.accepts.last)
            accept(Self.socket(channel))
            receiver.controlQueue.sync {}
            return channel
        }
        func plist(_ value: [String: Any]) throws -> Data {
            try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
        }
        func body() throws -> Data { try #require(CarControlRequests().reading(state.output).first).body }
        func pair() throws -> CarControlCipher {
            let ephemeral = Curve25519.KeyAgreement.PrivateKey()
            request("POST", "/pair-verify", body: PairingFields.encode([6: Data([1]), 3: ephemeral.publicKey.rawRepresentation]))
            let m2 = try PairingFields.decode(body())
            let carPublic = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: #require(m2[3]))
            let shared = try ephemeral.sharedSecretFromKeyAgreement(with: carPublic).withUnsafeBytes { Data($0) }
            self.shared = shared
            let key = CarPairingCrypto.derive(shared, salt: "Pair-Verify-Encrypt-Salt", info: "Pair-Verify-Encrypt-Info")
            let signature = try phoneKey.signature(for: ephemeral.publicKey.rawRepresentation + Data("phone".utf8) + carPublic.rawRepresentation)
            let encrypted = try CarPairingCrypto.seal(PairingFields.encode([1: Data("phone".utf8), 10: signature]), key: key, label: "PV-Msg03")
            request("POST", "/pair-verify", body: PairingFields.encode([6: Data([3]), 5: encrypted]))
            #expect(try PairingFields.decode(body())[7] == nil)
            return try CarControlCipher(readKey: CarPairingCrypto.derive(shared, salt: "Control-Salt", info: "Control-Read-Encryption-Key"),
                                        writeKey: CarPairingCrypto.derive(shared, salt: "Control-Salt", info: "Control-Write-Encryption-Key"))
        }
    }
}

private extension CarControlRequests {
    func reading(_ bytes: Data) throws -> [CarControlRequest] { var reader = self; return try reader.append(bytes) }
}
