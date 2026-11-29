import Foundation
import Mockable

/// A car's bidirectional accessory transport, bound to exactly one phone.
/// nil means a read timed out; empty bytes mean the phone disconnected.
@Mockable
protocol AccessoryBytes: AnyObject, Sendable {
    func open(phone: String) throws
    func receive(timeout: UInt32) throws -> Data?
    func send(_ bytes: Data) throws
    func close()
}
