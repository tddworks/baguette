import CNIOBoringSSL
import CryptoKit
import Foundation

/// The accessory side of SRP-6a: RFC 5054's 3072-bit group, generator 5,
/// SHA-512, and the CarPlay pairing username/code. No socket or wall clock.
final class CarPairingSRP {
    struct Proof { let sessionKey: Data; let proof: Data }
    enum Invalid: Error { case arithmetic, publicKey, proof, parameters }
    let salt: Data
    let publicKey: Data
    private let modulus: Integer
    private let verifier: Integer
    private let secret: Integer

    init(salt: Data = CarPairingSRP.random(16), secret: Data = CarPairingSRP.random(32)) throws {
        guard salt.count == 16, secret.count == 32, secret.contains(where: { $0 != 0 }) else { throw Invalid.parameters }
        self.salt = salt
        guard let prime = BN_get_rfc3526_prime_3072(nil) else { throw Invalid.arithmetic }
        let n = Integer(taking: prime), g = try Integer(Data([5]))
        self.modulus = n; self.secret = try Integer(secret)
        let x = try Integer(Self.hash(salt, Self.hash(Data("Pair-Setup:3939".utf8))))
        verifier = try g.power(x, modulus: n)
        let k = try Integer(Self.hash(n.bytes(padded: 384), g.bytes(padded: 384)))
        let kv = try k.multiply(verifier, modulus: n)
        let gb = try g.power(self.secret, modulus: n)
        publicKey = try kv.add(gb, modulus: n).bytes(padded: 384)
    }

    func verify(publicKey peer: Data, proof: Data) throws -> Proof {
        guard !peer.isEmpty, peer.count <= 384, proof.count == 64 else { throw Invalid.publicKey }
        let a = try Integer(peer)
        guard BN_is_zero(a.raw) == 0, BN_cmp(a.raw, modulus.raw) < 0 else { throw Invalid.publicKey }
        let paddedA = try a.bytes(padded: 384)
        let u = try Integer(Self.hash(paddedA, publicKey))
        guard BN_is_zero(u.raw) == 0 else { throw Invalid.publicKey }
        let vu = try verifier.power(u, modulus: modulus)
        let avu = try a.multiply(vu, modulus: modulus)
        let shared = try avu.power(secret, modulus: modulus)
        let key = Self.hash(try shared.bytes())
        let hN = Self.hash(try modulus.bytes()), hg = Self.hash(Data([5]))
        let xor = Data(zip(hN, hg).map { $0 ^ $1 })
        let expected = Self.hash(xor, Self.hash(Data("Pair-Setup".utf8)), salt, paddedA, publicKey, key)
        guard zip(expected, proof).reduce(UInt8(0), { $0 | ($1.0 ^ $1.1) }) == 0 else { throw Invalid.proof }
        return Proof(sessionKey: key, proof: Self.hash(paddedA, proof, key))
    }

    static func random(_ size: Int) -> Data { Data((0..<size).map { _ in UInt8.random(in: .min ... .max) }) }
    private static func hash(_ values: Data...) -> Data {
        var h = SHA512(); for value in values { h.update(data: value) }; return Data(h.finalize())
    }

    /// BoringSSL's arithmetic is already shipped for WebRTC. Constant-time
    /// modular exponentiation handles private exponents; buffers are cleared.
    private final class Integer {
        let raw: UnsafeMutablePointer<BIGNUM>
        init(taking raw: UnsafeMutablePointer<BIGNUM>) { self.raw = raw }
        init(_ bytes: Data) throws {
            guard let raw = bytes.withUnsafeBytes({ BN_bin2bn($0.bindMemory(to: UInt8.self).baseAddress, bytes.count, nil) })
            else { throw Invalid.arithmetic }
            self.raw = raw
        }
        deinit { BN_clear_free(raw) }
        func bytes(padded size: Int? = nil) throws -> Data {
            var bytes = [UInt8](repeating: 0, count: size ?? Int(BN_num_bytes(raw)))
            guard BN_bn2bin_padded(&bytes, bytes.count, raw) == 1 else { throw Invalid.arithmetic }
            return Data(bytes)
        }
        private func calculate(_ operation: (UnsafeMutablePointer<BIGNUM>, OpaquePointer) -> Int32) throws -> Integer {
            guard let result = BN_new() else { throw Invalid.arithmetic }
            guard let context = BN_CTX_new() else { BN_clear_free(result); throw Invalid.arithmetic }
            defer { BN_CTX_free(context) }
            guard operation(result, context) == 1 else { BN_clear_free(result); throw Invalid.arithmetic }
            return Integer(taking: result)
        }
        func power(_ exponent: Integer, modulus: Integer) throws -> Integer {
            try calculate { BN_mod_exp_mont_consttime($0, raw, exponent.raw, modulus.raw, $1, nil) }
        }
        func multiply(_ other: Integer, modulus: Integer) throws -> Integer {
            try calculate { BN_mod_mul($0, raw, other.raw, modulus.raw, $1) }
        }
        func add(_ other: Integer, modulus: Integer) throws -> Integer {
            try calculate { BN_mod_add($0, raw, other.raw, modulus.raw, $1) }
        }
    }
}
