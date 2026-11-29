import BaguetteDevice
import Foundation
import WebRTCKit

/// One paired phone's control, event and screen streams. Every callback is
/// serialized on the receiving car's control lane.
final class CarControlPeer: @unchecked Sendable {
    private let socket: any CarSocket
    private weak var receiver: NativeCarReceiver?
    private let pairing: CarPairingExchange
    private var requests = CarControlRequests()
    private var cipher: CarControlCipher?
    private var eventCipher: CarControlCipher?
    private var eventRequests = CarControlRequests()
    private var eventSocket: (any CarSocket)?
    private var videoSocket: (any CarSocket)?
    private var events: (any CarListener)?
    private var screen: (any CarListener)?
    private var videoPackets: CarVideoPackets?
    private var timing: (any Datagrams)?
    private var timer: DispatchSourceTimer?
    private var eventSequence = 0
    private var stopped = false

    init(socket: any CarSocket, receiver: NativeCarReceiver) {
        self.socket = socket; self.receiver = receiver
        pairing = CarPairingExchange(identifier: receiver.pairingID, key: receiver.pairingKey, phones: receiver.pairedPhones)
    }
    func start() {
        socket.start(onBytes: { [weak self] bytes in
            guard let self, let receiver = self.receiver else { return }
            receiver.controlQueue.async { self.receive(bytes) }
        }, onEnd: { [weak self] in
            guard let self, let receiver = self.receiver else { return }
            receiver.controlQueue.async { self.stop() }
        })
    }
    private func receive(_ bytes: Data) {
        guard !stopped else { return }
        do {
            let plain = try cipher == nil ? bytes : cipher!.open(bytes)
            for request in try requests.append(plain) {
                log("[carplay] \(request.method) \(request.path)")
                let reply = try answer(request)
                socket.send(try cipher == nil ? reply : cipher!.seal(reply))
                if cipher == nil, let keys = pairing.controlKeys {
                    cipher = try CarControlCipher(readKey: keys.read, writeKey: keys.write)
                }
            }
        } catch { log("[carplay] control failed: \(error)"); stop() }
    }
    private func answer(_ request: CarControlRequest) throws -> Data {
        guard let receiver else { throw NativeCarReceiver.Failure.stopped }
        let path = String(request.path.split(separator: "?").first ?? "")
        if request.method == "OPTIONS" { return request.response() }
        switch path {
        case "/info": return request.response(body: try plist(receiver.description.info), type: "application/x-apple-binary-plist")
        case "/pair-setup":
            let body = try pairing.setup(request.body)
            receiver.pairedPhones = pairing.phones
            return request.response(body: body, type: "application/pairing+tlv8")
        case "/pair-verify": return request.response(body: try pairing.verify(request.body), type: "application/pairing+tlv8")
        default: break
        }
        guard let shared = pairing.sharedSecret else { return request.response(status: 470) }
        if path == "/auth-setup" {
            return request.response(body: try CarSessionAuthentication.answer(request.body, identity: receiver.identity))
        }
        if request.method == "SETUP" { return request.response(body: try setup(request.body, shared: shared), type: "application/x-apple-binary-plist") }
        if request.method == "TEARDOWN" { return request.response() }
        if path == "/feedback" { return request.response(body: try plist(["streams": [[String: Any]]()]), type: "application/x-apple-binary-plist") }
        return request.response()
    }

    private func setup(_ data: Data, shared: Data) throws -> Data {
        guard let receiver, let offer = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { throw CarControlRequests.Invalid.header }
        if let streams = offer["streams"] as? [[String: Any]] {
            var response: [[String: Any]] = []
            for stream in streams where (stream["type"] as? NSNumber)?.intValue == 110 {
                guard let connectionID = stream["streamConnectionID"] as? NSNumber else { throw CarControlRequests.Invalid.header }
                let key = CarPairingCrypto.derive(shared, salt: "DataStream-Salt\(connectionID.uint64Value)", info: "DataStream-Output-Encryption-Key")
                videoSocket?.close(); screen?.stop()
                videoPackets = try CarVideoPackets(key: key)
                let listener = receiver.makeListener()
                let port = try listener.start(address: receiver.address) { [weak self] socket in
                    guard let self, let receiver = self.receiver else { socket.close(); return }
                    receiver.controlQueue.async {
                        self.videoSocket = socket
                        socket.start(onBytes: { [weak self] bytes in
                            guard let self, let receiver = self.receiver else { return }
                            receiver.controlQueue.async {
                                do { for event in try self.videoPackets?.append(bytes) ?? [] { try receiver.video(event) } }
                                catch { log("[carplay] video failed: \(error)"); self.stop() }
                            }
                        }, onEnd: {})
                    }
                }
                screen = listener
                response.append(["type": 110, "dataPort": Int(port)])
            }
            return try plist(["streams": response])
        }
        events?.stop(); eventSocket?.close(); timer?.cancel(); timing?.close()
        let listener = receiver.makeListener()
        eventCipher = try CarControlCipher(
            readKey: CarPairingCrypto.derive(shared, salt: "Events-Salt", info: "Events-Read-Encryption-Key"),
            writeKey: CarPairingCrypto.derive(shared, salt: "Events-Salt", info: "Events-Write-Encryption-Key"))
        let port = try listener.start(address: receiver.address) { [weak self] socket in
            guard let self, let receiver = self.receiver else { socket.close(); return }
            receiver.controlQueue.async {
                self.eventSocket = socket
                socket.start(onBytes: { [weak self] bytes in
                    guard let self, let receiver = self.receiver else { return }
                    receiver.controlQueue.async { self.eventBytes(bytes) }
                }, onEnd: {})
            }
        }
        events = listener
        let udp = try receiver.makeDatagrams()
        timing = udp
        let timingPort = udp.addresses.first(where: { $0.description.hasPrefix(receiver.address + ":") })?.port ?? 0
        let peerIP = socket.peer.split(separator: ".").compactMap { UInt8($0) }
        if peerIP.count == 4, let offeredPort = offer["timingPort"] as? NSNumber, offeredPort.uint16Value > 0 {
            let peer = DatagramAddress(ip: peerIP, port: offeredPort.uint16Value)
            udp.onReceive { [weak udp] data, from in
                guard from == peer,
                      let reply = CarTiming.answer(data, timestamp: CarTiming.timestamp(unix: Date().timeIntervalSince1970)) else { return }
                udp?.send(reply, to: peer)
            }
            let timer = DispatchSource.makeTimerSource(queue: receiver.controlQueue)
            timer.schedule(deadline: .now(), repeating: 1)
            timer.setEventHandler { [weak udp] in
                let packet = CarTiming.request(timestamp: CarTiming.timestamp(unix: Date().timeIntervalSince1970))
                udp?.send(packet, to: peer)
            }
            timer.resume(); self.timer = timer
        }
        return try plist(["eventPort": Int(port), "timingPort": Int(timingPort), "enabledFeatures": [String]()])
    }

    private func eventBytes(_ bytes: Data) {
        do {
            guard let plain = try eventCipher?.open(bytes) else { return }
            for request in try eventRequests.append(plain) where request.method != "RESPONSE" {
                if let response = try eventCipher?.seal(request.response()) { eventSocket?.send(response) }
            }
        } catch { log("[carplay] events failed: \(error)") }
    }
    @discardableResult
    func touch(_ report: Data) -> Bool {
        guard !stopped, let socket = eventSocket, eventCipher != nil else { return false }
        do {
            let body = try plist(["type": "hidSendReport", "uuid": CarDescription.touchID, "hidReport": report])
            eventSequence += 1
            let request = Data("POST /command HTTP/1.1\r\nCSeq: \(eventSequence)\r\nContent-Type: application/x-apple-binary-plist\r\nContent-Length: \(body.count)\r\n\r\n".utf8) + body
            guard let encrypted = try eventCipher?.seal(request) else { return false }
            socket.send(encrypted)
            return true
        } catch { log("[carplay] touch failed: \(error)"); return false }
    }
    func stop() {
        guard !stopped else { return }
        stopped = true
        receiver?.ended(self)
        timer?.cancel(); timer = nil; timing?.close(); timing = nil
        eventSocket?.close(); videoSocket?.close(); events?.stop(); screen?.stop(); socket.close()
    }
    private func plist(_ value: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
    }
}
