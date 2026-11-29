import CryptoKit
import Foundation
import Mockable
import Testing
@testable import BaguetteDeviceFamilies

@Suite("AccessoryConnection")
struct AccessoryConnectionTests {
    @Test func `should authenticate the car when the selected iPhone accepts its proof`() throws {
        let channel = MockAccessoryBytes()
        given(channel).open(phone: .value("selected-phone")).willReturn(())
        given(channel).send(.any).willReturn(())
        given(channel).close().willReturn(())
        let input = Inputs([
            AccessoryPacket(control: 0xc0, sequence: 20, acknowledgement: 99, session: 0,
                            payload: Data([1, 4, 0xff, 0xff, 0x0f, 0xa0, 1, 0xf4, 4, 3, 10, 0, 2])).bytes,
            AccessoryPacket(control: 0x40, sequence: 21, acknowledgement: 99, session: 10,
                            payload: AccessoryMessage(id: 0xaa02, parameters: [.init(id: 0, value: Data(repeating: 1, count: 32))]).bytes).bytes,
            AccessoryPacket(control: 0x40, sequence: 22, acknowledgement: 100, session: 10,
                            payload: AccessoryMessage(id: 0xaa05).bytes).bytes,
        ])
        given(channel).receive(timeout: .any).willProduce { _ in input.next() }
        let connection = try connection(channel)
        try connection.open(phone: "selected-phone", at: 0)
        for time: UInt64 in [1, 2, 3] { _ = try connection.poll(at: time) }
        #expect(connection.state == .authenticated)
        #expect(connection.isOpen)
        connection.close()
        #expect(!connection.isOpen)
    }

    @Test func `should disconnect the car when the iPhone closes the cable`() throws {
        let channel = MockAccessoryBytes()
        given(channel).open(phone: .any).willReturn(())
        given(channel).send(.any).willReturn(())
        given(channel).close().willReturn(())
        given(channel).receive(timeout: .any).willReturn(Data())
        let connection = try connection(channel)
        try connection.open(phone: "selected-phone", at: 0)
        #expect(throws: (any Error).self) { try connection.poll(at: 1) }
        #expect(!connection.isOpen)
    }

    @Test func `should stop waiting for the car when the iPhone never negotiates`() throws {
        let channel = MockAccessoryBytes()
        given(channel).open(phone: .any).willReturn(())
        given(channel).send(.any).willReturn(())
        given(channel).close().willReturn(())
        given(channel).receive(timeout: .any).willReturn(nil)
        let connection = try connection(channel)
        try connection.open(phone: "selected-phone", at: 0)
        #expect(throws: (any Error).self) { try connection.poll(at: 25_001) }
        #expect(!connection.isOpen)
    }

    @Test func `should stay disconnected when the selected iPhone cannot be reached`() throws {
        let channel = MockAccessoryBytes()
        given(channel).open(phone: .any).willThrow(POSIXError(.ENODEV))
        let connection = try connection(channel)
        #expect(throws: (any Error).self) { try connection.open(phone: "phone", at: 0) }
        #expect(!connection.isOpen)
        #expect(throws: (any Error).self) { try connection.poll(at: 0) }
    }

    private func connection(_ channel: MockAccessoryBytes) throws -> AccessoryConnection {
        AccessoryConnection(identity: try AccessoryIdentity(privateKey: P256.Signing.PrivateKey().derRepresentation,
                                                              certificate: Data([1])), bytes: channel)
    }
    private final class Inputs: @unchecked Sendable {
        private var values: [Data]
        private let lock = NSLock()
        init(_ values: [Data]) { self.values = values }
        func next() -> Data? { lock.withLock { values.isEmpty ? nil : values.removeFirst() } }
    }
}
