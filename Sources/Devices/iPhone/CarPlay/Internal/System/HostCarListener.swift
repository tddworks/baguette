import Foundation
import Network

final class HostCarListener: CarListener, @unchecked Sendable {
    private var listener: NWListener?
    private let advertisement: CarAdvertisement?
    init(advertisement: CarAdvertisement? = nil) { self.advertisement = advertisement }
    private let queue = DispatchQueue(label: "baguette.car.listener")
    func start(address: String, onConnection: @escaping @Sendable (any CarSocket) -> Void) throws -> UInt16 {
        stop()
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: NWEndpoint.Host(address), port: .any)
        let listener = try NWListener(using: parameters)
        if let advertisement {
            var record = NWTXTRecord()
            for (key, value) in advertisement.entries { record[key] = value }
            listener.service = NWListener.Service(name: "Baguette", type: "_airplay._tcp", txtRecord: record)
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            switch state { case .ready, .failed: ready.signal(); default: break }
        }
        listener.newConnectionHandler = { onConnection(HostCarSocket($0)) }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success, let port = listener.port else {
            listener.cancel(); throw POSIXError(.EADDRNOTAVAIL)
        }
        self.listener = listener
        return port.rawValue
    }
    func stop() { listener?.cancel(); listener = nil }
}
