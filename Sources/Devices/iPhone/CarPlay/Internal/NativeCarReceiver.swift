import BaguetteDevice
import CryptoKit
import Foundation
import IOSurface
import WebRTCKit

/// A car for one cabled iPhone. Its accessory conversation and receiving
/// session have separate lanes; the phone's USB network is the only listener.
final class NativeCarReceiver: Screen, ReceivingCar, @unchecked Sendable {
    enum Failure: Error { case networkUnavailable, stopped }
    let phone: String
    let identity: AccessoryIdentity
    let description: CarDescription
    let address: String
    let pairingID: String
    let pairingKey: Curve25519.Signing.PrivateKey
    var pairedPhones: [String: Data] = [:] // confined to controlQueue
    let makeListener: @Sendable () -> any CarListener
    let makeDatagrams: @Sendable () throws -> any Datagrams
    let controlQueue = DispatchQueue(label: "baguette.car.control")
    private let accessoryQueue = DispatchQueue(label: "baguette.car.accessory")
    private let listener: any CarListener
    private let decoder: any H264Decoder
    private let cable: any AccessoryBytes
    private let lock = NSLock()
    private var running = false
    private var onFrame: (@Sendable (IOSurface) -> Void)?
    private var peers: [CarControlPeer] = []
    private var videoGeneration: UInt64 = 0
    private var newest: IOSurface?
    private var shared: SharedScreen?
    private var failure: (any Error)?
    var size: Size? {
        lock.withLock { newest.map { Size(width: Double(IOSurfaceGetWidth($0)), height: Double(IOSurfaceGetHeight($0))) } }
    }
    var hasPicture: Bool { lock.withLock { newest != nil } }
    var lastFailure: (any Error)? { lock.withLock { failure } }

    init(phone: String, identity: AccessoryIdentity, screen: CarScreen = .standard,
         network: (address: String, deviceID: String)? = nil,
         listener: (any CarListener)? = nil, decoder: any H264Decoder = VTH264Decoder(),
         cable: (any AccessoryBytes)? = nil,
         makeListener: @escaping @Sendable () -> any CarListener = { HostCarListener() },
         makeDatagrams: @escaping @Sendable () throws -> any Datagrams = { try UDPDatagrams() }) throws {
        self.phone = phone; self.identity = identity
        self.makeListener = makeListener; self.makeDatagrams = makeDatagrams
        let pairingID = UUID().uuidString, pairingKey = Curve25519.Signing.PrivateKey()
        self.pairingID = pairingID; self.pairingKey = pairingKey
        self.decoder = decoder; self.cable = try cable ?? HostAccessoryBytes()
        let selected: (address: String, deviceID: String)
        if let network { selected = network }
        else {
            let tree = try HostCarUSBNetwork.snapshot()
            guard let interface = CarUSBNetwork.interfaces(in: tree, phone: phone).first,
                  let address = HostCarUSBNetwork.ipv4(interface: interface),
                  let mac = HostCarUSBNetwork.mac(interface: interface) else { throw Failure.networkUnavailable }
            selected = (address, mac)
        }
        address = selected.address
        description = try CarDescription(screen: screen, deviceID: selected.deviceID)
        self.listener = listener ?? HostCarListener(advertisement: CarAdvertisement(
            deviceID: selected.deviceID, pairingID: pairingID, publicKey: pairingKey.publicKey.rawRepresentation))
    }

    func start(onFrame: @escaping @Sendable (IOSurface) -> Void) throws {
        try controlQueue.sync {
            if lock.withLock({ running }) {
                let seed = lock.withLock { self.onFrame = onFrame; return newest }
                if let seed { DispatchQueue.global().async { onFrame(seed) } }; return
            }
            let port = try listener.start(address: address) { [weak self] socket in
                guard let self else { socket.close(); return }
                self.controlQueue.async {
                    guard self.lock.withLock({ self.running }) else { socket.close(); return }
                    self.peers.forEach { $0.stop() }; self.peers.removeAll()
                    let peer = CarControlPeer(socket: socket, receiver: self)
                    self.peers.append(peer); peer.start()
                }
            }
            lock.withLock { running = true; self.onFrame = onFrame; failure = nil; newest = nil }
            accessoryQueue.async { [self] in accessory(port: port) }
        }
    }

    func attach() throws {
        if hasPicture { return }
        try start { _ in }
        let deadline = ProcessInfo.processInfo.systemUptime + 30
        while !hasPicture, ProcessInfo.processInfo.systemUptime < deadline {
            if let error = lastFailure { stop(); throw error }
            Thread.sleep(forTimeInterval: 0.02)
        }
        guard hasPicture else { stop(); throw NativeCarPlayError.noPicture }
    }

    func screen() -> any Screen {
        lock.withLock {
            if shared == nil { shared = SharedScreen { [weak self] in NativeCarScreen(receiver: self) } }
            return shared!.view()
        }
    }

    func report(_ contacts: [Contact], touching: Bool, edge: DeviceEdge?) -> Bool {
        guard contacts.count == 1, let contact = contacts.first, contact.x.isFinite, contact.y.isFinite else { return false }
        return report(contact, touching: touching)
    }

    func stop() {
        lock.withLock { running = false; onFrame = nil; newest = nil; videoGeneration &+= 1 }
        controlQueue.sync {
            listener.stop(); peers.forEach { $0.stop() }; peers.removeAll(); decoder.stop()
        }
        accessoryQueue.sync {}
    }

    private func accessory(port: UInt16) {
        guard lock.withLock({ running }) else { return }
        let connection = AccessoryConnection(identity: identity, bytes: cable)
        defer { connection.close() }
        let started = ProcessInfo.processInfo.systemUptime
        func now() -> UInt64 { UInt64((ProcessInfo.processInfo.systemUptime - started) * 1_000) }
        do {
            try connection.open(phone: phone, at: 0)
            var available = false
            var invitedAt: UInt64?
            while lock.withLock({ running }) {
                let time = now()
                for message in try connection.poll(at: time) {
                    if message.id == 0x4300 {
                        available = CarAvailability(message).acceptsSession
                        if !available { invitedAt = nil }
                    }
                    if message.id == 0xaa05 { log("[carplay] Baguette accessory authenticated") }
                }
                if available, lock.withLock({ running }), !hasPicture, invitedAt == nil || time - invitedAt! >= 2_000 {
                    try connection.send(invitation(port: port), at: time)
                    invitedAt = time
                    log("[carplay] invited selected iPhone to receiving session")
                }
            }
        } catch {
            lock.withLock { failure = error; running = false; newest = nil; videoGeneration &+= 1 }
            log("[carplay] accessory connection ended: \(error)")
        }
    }

    private func invitation(port: UInt16) -> AccessoryMessage {
        func text(_ value: String) -> Data { Data((value + "\0").utf8) }
        return AccessoryMessage(id: 0x4301, parameters: [
            .init(id: 0, value: AccessoryMessage.Parameter(id: 0, value: text(address)).bytes),
            .init(id: 2, value: Data([0, 0, UInt8(port >> 8), UInt8(port & 255)])),
            .init(id: 3, value: text(description.deviceID)), .init(id: 4, value: text(pairingID)),
            .init(id: 5, value: text("950.7.1")),
        ])
    }

    func video(_ event: CarVideoPackets.Event) throws {
        switch event {
        case .configuration(let record):
            let generation = lock.withLock { videoGeneration &+= 1; return videoGeneration }
            try decoder.configure(description: record) { [weak self] surface in
                guard let self else { return }
                let consumer = self.lock.withLock { () -> (@Sendable (IOSurface) -> Void)? in
                    guard self.running, self.videoGeneration == generation else { return nil }
                    self.newest = surface; return self.onFrame
                }
                consumer?(surface)
            }
            log("[carplay] H.264 screen configured")
        case .picture(let bytes): decoder.decode(bytes)
        }
    }

    func ended(_ peer: CarControlPeer) {
        guard peers.last === peer else { return }
        let wasRunning = lock.withLock { () -> Bool in
            guard running else { return false }
            newest = nil; videoGeneration &+= 1
            return true
        }
        if wasRunning { decoder.stop() }
    }

    func report(_ contact: Contact, touching: Bool) -> Bool {
        guard hasPicture else { return false }
        return controlQueue.sync { peers.last?.touch(description.touch(contact, touching: touching)) ?? false }
    }
}

private final class NativeCarScreen: Screen, @unchecked Sendable {
    private weak var receiver: NativeCarReceiver?
    init(receiver: NativeCarReceiver?) { self.receiver = receiver }
    func start(onFrame: @escaping @Sendable (IOSurface) -> Void) throws {
        guard let receiver else { throw NativeCarPlayError.noPicture }
        try receiver.start(onFrame: onFrame)
    }
    func stop() { receiver?.stop() }
}
