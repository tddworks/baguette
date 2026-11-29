import Foundation

/// The iPhone can announce USB and wireless availability in the same message.
/// An unavailable or malformed announcement is never an invitation to connect.
struct CarAvailability {
    let acceptsSession: Bool
    init(_ message: AccessoryMessage) {
        acceptsSession = message.id == 0x4300 && message.parameters.contains { group in
            guard group.id == 0 || group.id == 1,
                  let fields = try? AccessoryMessage.Parameter.decode(group.value),
                  let available = fields.first(where: { $0.id == 0 })?.value else { return false }
            return available == Data([1])
        }
    }
}
