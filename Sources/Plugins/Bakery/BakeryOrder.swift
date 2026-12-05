import BaguetteDevice
import BaguetteDeviceFamilies
import Foundation

/// What a user asks a bakery for: a reference, and the plugin named — on
/// the command line, else in the reference — if any. Filled from the
/// bakery's menu, or refused with the reason.
///
/// No I/O lives here. The App orchestrator (`check `) clones the
/// repo and copies the entries an order is filled with; this type only
/// decides *which*, so the decision is exhaustively unit-tested.
struct BakeryOrder: Equatable, Sendable {
    let ref: BakeryRef
    /// The plugin named on the command line, which wins over the reference's.
    let requested: String?

    /// The menu entries this order names: the plugin asked for by name,
    /// else the reference's, else the only one a single-plugin bakery has.
    /// A bare reference to a bakery of several is ambiguous rather than
    /// "install everything" — the user should say which.
    func fill(from menu: BakeryMenu) throws -> [BakeryMenu.Entry] {
        let available = menu.entries.map(\.name)

        if let name = requested ?? ref.plugin {
            guard let entry = menu.entry(named: name) else {
                throw Unfillable.notOffered(name: name, available: available)
            }
            return [entry]
        }

        if menu.entries.count == 1 {
            return menu.entries
        }
        throw Unfillable.ambiguous(available: available)
    }

    /// Why an order can't be filled from a menu.
    enum Unfillable: Error, Equatable, CustomStringConvertible {
        case ambiguous(available: [String])
        case notOffered(name: String, available: [String])

        var description: String {
            switch self {
            case .ambiguous(let available):
                return """
                    this bakery offers more than one plugin — name which: \
                    \(available.joined(separator: ", "))
                    """
            case .notOffered(let name, let available):
                return """
                    no plugin \"\(name)\" in this bakery — it offers: \
                    \(available.joined(separator: ", "))
                    """
            }
        }
    }
}
