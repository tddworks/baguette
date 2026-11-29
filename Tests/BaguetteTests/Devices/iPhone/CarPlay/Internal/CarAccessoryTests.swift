import CryptoKit
import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("CarAccessory")
struct CarAccessoryTests {
    @Test func `should describe Baguette as a car when the iPhone requests identification`() throws {
        var car = try accessory()
        let replies = try car.answer(AccessoryMessage(id: 0x1d00))
        let information = try #require(replies.first)
        #expect(information.id == 0x1d01)
        #expect(information.parameters.first { $0.id == 0 }?.value == Data("Baguette\0".utf8))
        #expect(information.parameters.first { $0.id == 8 }?.value == Data([2]))
        #expect(information.parameters.contains { $0.id == 16 })
        #expect(!information.parameters.contains { $0.id == 17 })
    }

    @Test func `should supply the car's certificate when the iPhone requests its identity`() throws {
        var car = try accessory()
        let replies = try car.answer(AccessoryMessage(id: 0xaa00))
        #expect(replies == [AccessoryMessage(id: 0xaa01, parameters: [.init(id: 0, value: Data([1]))])])
    }

    @Test func `should prove possession of the car's key when the iPhone challenges it`() throws {
        let key = P256.Signing.PrivateKey()
        var car = CarAccessory(identity: try AccessoryIdentity(privateKey: key.derRepresentation, certificate: Data([1])))
        let digest = SHA256.hash(data: Data("iPhone challenge".utf8))
        let replies = try car.answer(AccessoryMessage(id: 0xaa02, parameters: [.init(id: 0, value: Data(digest))]))
        let reply = try #require(replies.first)
        let signature = try P256.Signing.ECDSASignature(rawRepresentation: #require(reply.parameters.first).value)
        #expect(reply.id == 0xaa03)
        #expect(key.publicKey.isValidSignature(signature, for: digest))
        #expect(car.state == .authenticating)
        _ = try car.answer(AccessoryMessage(id: 0xaa05))
        #expect(car.state == .authenticated)
    }

    @Test func `should reject the car's connection when the iPhone refuses its identity`() throws {
        var car = try accessory()
        #expect(throws: (any Error).self) { try car.answer(AccessoryMessage(id: 0xaa04)) }
        #expect(car.state == .rejected)
    }

    @Test func `should reject the car's connection when the iPhone refuses its description`() throws {
        var car = try accessory()
        #expect(throws: (any Error).self) { try car.answer(AccessoryMessage(id: 0x1d03)) }
        #expect(car.state == .rejected)
    }

    @Test func `should reject an authentication challenge when the iPhone supplies no digest`() throws {
        var car = try accessory()
        #expect(throws: (any Error).self) { try car.answer(AccessoryMessage(id: 0xaa02)) }
        #expect(car.state == .rejected)
    }

    @Test func `should remain unauthenticated when the iPhone has not challenged the car`() throws {
        var car = try accessory()
        #expect(throws: (any Error).self) { try car.answer(AccessoryMessage(id: 0xaa05)) }
        #expect(car.state != .authenticated)
    }

    private func accessory() throws -> CarAccessory {
        CarAccessory(identity: try AccessoryIdentity(privateKey: P256.Signing.PrivateKey().derRepresentation,
                                                      certificate: Data([1])))
    }
}
