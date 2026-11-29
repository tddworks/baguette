import Foundation
import Testing
@testable import BaguetteDeviceFamilies

@Suite("CarPairingSRP")
struct CarPairingSRPTests {
    @Test func `should agree on a private pairing secret when the iPhone proves its pairing code`() throws {
        let vector = try fixture()
        let server = try CarPairingSRP(salt: vector["salt"]!, secret: vector["secret"]!)
        #expect(server.publicKey == vector["publicKey"])
        let proof = try server.verify(publicKey: vector["phonePublicKey"]!, proof: vector["phoneProof"]!)
        #expect(proof.sessionKey == vector["sessionKey"])
        #expect(proof.proof == vector["proof"])
    }

    @Test func `should refuse pairing when the iPhone supplies the wrong pairing proof`() throws {
        let vector = try fixture()
        let server = try CarPairingSRP(salt: vector["salt"]!, secret: vector["secret"]!)
        #expect(throws: (any Error).self) { try server.verify(publicKey: vector["phonePublicKey"]!, proof: Data(count: 64)) }
    }

    @Test func `should refuse pairing when the iPhone supplies a zero public key`() throws {
        let server = try CarPairingSRP(salt: Data(repeating: 1, count: 16), secret: Data(repeating: 2, count: 32))
        #expect(throws: (any Error).self) { try server.verify(publicKey: Data(count: 384), proof: Data(count: 64)) }
    }

    private func fixture() throws -> [String: Data] {
        let url = try #require(Bundle.module.url(forResource: "car-pairing-srp", withExtension: "json", subdirectory: "Fixtures"))
        let values = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
        return values.mapValues { hex in
            Data(stride(from: 0, to: hex.count, by: 2).map {
                UInt8(hex.dropFirst($0).prefix(2), radix: 16)!
            })
        }
    }
}
