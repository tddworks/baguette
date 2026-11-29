import Foundation
import Mockable

@Mockable
protocol CarSocket: AnyObject, Sendable {
    var peer: String { get }
    func start(onBytes: @escaping @Sendable (Data) -> Void, onEnd: @escaping @Sendable () -> Void)
    func send(_ bytes: Data)
    func close()
}

@Mockable
protocol CarListener: AnyObject, Sendable {
    func start(address: String, onConnection: @escaping @Sendable (any CarSocket) -> Void) throws -> UInt16
    func stop()
}
