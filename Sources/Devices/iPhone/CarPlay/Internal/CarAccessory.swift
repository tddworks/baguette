import Foundation

/// The car's identification and authentication conversation. The accessory
/// link transports its messages; neither this value nor the identity knows USB.
struct CarAccessory {
    enum State: Equatable { case identifying, authenticating, authenticated, rejected }
    enum Rejection: Error { case description, identity, challenge, unexpectedAcceptance }
    private(set) var state: State = .identifying
    private let identity: AccessoryIdentity
    private var provedIdentity = false

    init(identity: AccessoryIdentity) { self.identity = identity }

    mutating func answer(_ message: AccessoryMessage) throws -> [AccessoryMessage] {
        guard state != .rejected else { throw Rejection.identity }
        switch message.id {
        case 0x1d00: return [identification]
        case 0x1d02: state = provedIdentity ? state : .authenticating; return []
        case 0x1d03: state = .rejected; throw Rejection.description
        case 0xaa00:
            state = .authenticating
            return [AccessoryMessage(id: 0xaa01, parameters: [.init(id: 0, value: identity.certificate)])]
        case 0xaa02:
            guard let digest = message.parameters.first(where: { $0.id == 0 })?.value, digest.count == 32 else {
                state = .rejected; throw Rejection.challenge
            }
            let proof = try identity.proof(for: digest)
            provedIdentity = true; state = .authenticating
            return [AccessoryMessage(id: 0xaa03, parameters: [.init(id: 0, value: proof)])]
        case 0xaa04: state = .rejected; throw Rejection.identity
        case 0xaa05:
            guard provedIdentity else { state = .rejected; throw Rejection.unexpectedAcceptance }
            state = .authenticated
            return [
                AccessoryMessage(id: 0xae03, parameters: [.init(id: 0, value: AccessoryWire.word(500)), .init(id: 1, value: Data([1]))]),
                AccessoryMessage(id: 0x5000), AccessoryMessage(id: 0x5200),
                subscription(0xae00, fields: [4, 5, 6]), subscription(0x4157, fields: [0, 4, 5]),
                subscription(0x4154, fields: [0, 1, 2, 3, 4, 11]),
            ]
        default: return []
        }
    }

    private func subscription(_ id: UInt16, fields: [UInt16]) -> AccessoryMessage {
        AccessoryMessage(id: id, parameters: fields.map { .init(id: $0, value: Data()) })
    }

    private var identification: AccessoryMessage {
        func text(_ value: String) -> Data { Data((value + "\0").utf8) }
        func words(_ values: [Int]) -> Data { values.reduce(into: Data()) { $0.append(AccessoryWire.word($1)) } }
        func group(_ fields: [AccessoryMessage.Parameter]) -> Data {
            fields.reduce(into: Data()) { $0.append($1.bytes) }
        }
        let descriptions = ["Baguette", "Car", "tddworks", "Baguette-Car", "1.0", "1.0"]
        var fields = descriptions.enumerated().map { AccessoryMessage.Parameter(id: UInt16($0.offset), value: text($0.element)) }
        fields += [
            .init(id: 6, value: words([0xaa01, 0xaa03, 0x5000, 0x5002, 0x5200, 0x5203, 0xae00, 0xae02,
                                      0xae03, 0x4157, 0x4159, 0x4154, 0x4156, 0x4301, 0x5703])),
            .init(id: 7, value: words([0xaa00, 0xaa02, 0xaa04, 0xaa05, 0xea00, 0xea01, 0x5001, 0x5201,
                                      0x5202, 0xae01, 0x4158, 0x4155, 0x4300, 0x4e0d, 0x4e0e, 0x5702])),
            .init(id: 8, value: Data([2])), .init(id: 9, value: AccessoryWire.word(20)),
            .init(id: 10, value: group([
                .init(id: 0, value: Data([1])), .init(id: 1, value: text("org.tddworks.baguette.carplay")),
                .init(id: 2, value: Data([4])),
            ])),
            .init(id: 12, value: text("en")), .init(id: 13, value: text("en")),
            .init(id: 16, value: group([
                .init(id: 0, value: AccessoryWire.word(0)), .init(id: 1, value: text("USB")),
                .init(id: 2, value: Data()), .init(id: 3, value: Data([3])),
                .init(id: 4, value: Data()), .init(id: 5, value: Data()),
            ])),
            .init(id: 30, value: group([
                .init(id: 0, value: AccessoryWire.word(42)), .init(id: 1, value: text("Navigation")),
                .init(id: 2, value: AccessoryWire.word(64)), .init(id: 4, value: AccessoryWire.word(64)),
                .init(id: 6, value: AccessoryWire.word(8)),
            ])),
        ]
        return AccessoryMessage(id: 0x1d01, parameters: fields)
    }
}
