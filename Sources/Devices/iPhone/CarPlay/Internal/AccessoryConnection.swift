import Foundation

/// Owns a single accessory conversation. Its caller serializes open/poll/close
/// on one lane; transport reads are bounded so cancellation never waits forever.
final class AccessoryConnection {
    enum Failure: Error { case disconnected, authenticationTimeout; case negotiation(String) }
    private let identity: AccessoryIdentity
    private let bytes: any AccessoryBytes
    private var link = AccessoryLink()
    private var car: CarAccessory
    private var lastProgress: UInt64 = 0
    private(set) var isOpen = false
    var state: CarAccessory.State { car.state }

    init(identity: AccessoryIdentity, bytes: any AccessoryBytes) {
        self.identity = identity; self.bytes = bytes; self.car = CarAccessory(identity: identity)
    }

    func open(phone: String, at now: UInt64) throws {
        close()
        link = AccessoryLink(); car = CarAccessory(identity: identity); lastProgress = now
        do {
            try bytes.open(phone: phone)
            isOpen = true
            try send(link.start(at: now))
        } catch { close(); throw error }
    }

    @discardableResult
    func poll(at now: UInt64) throws -> [AccessoryMessage] {
        guard isOpen else { throw Failure.disconnected }
        do {
            var messages: [AccessoryMessage] = []
            if let incoming = try bytes.receive(timeout: 100) {
                guard !incoming.isEmpty else { throw Failure.disconnected }
                let result = link.receive(incoming, at: now)
                try send(result.outgoing)
                for message in result.messages {
                    for answer in try car.answer(message) { try send(link.send(answer, at: now)) }
                    messages.append(message)
                }
                if !messages.isEmpty { lastProgress = now }
            }
            try send(link.tick(at: now))
            guard link.state != .closed else { throw Failure.negotiation(link.endReason ?? "unknown") }
            if state != .authenticated, now - lastProgress >= 25_000 { throw Failure.authenticationTimeout }
            return messages
        } catch { close(); throw error }
    }

    func send(_ message: AccessoryMessage, at now: UInt64) throws {
        guard isOpen, state == .authenticated else { throw Failure.disconnected }
        try send(link.send(message, at: now))
    }

    func close() { if isOpen { bytes.close() }; isOpen = false }
    private func send(_ data: Data) throws { if !data.isEmpty { try bytes.send(data) } }
}
