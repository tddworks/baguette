import Foundation
import Network

final class HostCarSocket: CarSocket, @unchecked Sendable {
    private let connection: NWConnection
    private let queue = DispatchQueue(label: "baguette.car.socket")
    private var onEnd: (@Sendable () -> Void)?
    init(_ connection: NWConnection) { self.connection = connection }
    var peer: String {
        if case .hostPort(let host, _) = connection.endpoint { return "\(host)" }
        return ""
    }
    func start(onBytes: @escaping @Sendable (Data) -> Void, onEnd: @escaping @Sendable () -> Void) {
        self.onEnd = onEnd
        connection.stateUpdateHandler = { state in
            if case .failed = state { onEnd() }
        }
        connection.start(queue: queue)
        receive(onBytes)
    }
    private func receive(_ handler: @escaping @Sendable (Data) -> Void) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, done, error in
            if let data, !data.isEmpty { handler(data) }
            if done || error != nil { self?.onEnd?() }
            else { self?.receive(handler) }
        }
    }
    func send(_ bytes: Data) {
        connection.send(content: bytes, completion: .contentProcessed { [weak self] error in
            if error != nil { self?.onEnd?() }
        })
    }
    func close() { connection.cancel() }
}
