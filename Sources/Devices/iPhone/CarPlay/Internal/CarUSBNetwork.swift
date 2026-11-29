import Foundation

/// Select only NCM descendants belonging to the chosen phone. A tethering
/// interface or a second connected iPhone must never become this car's network.
enum CarUSBNetwork {
    static func interfaces(in tree: [[String: Any]], phone: String) -> [String] {
        func identity(_ value: String) -> String { value.lowercased().filter { $0.isLetter || $0.isNumber } }
        func collect(_ node: [String: Any], selected: Bool, ncm: Bool) -> [String] {
            let matches = (node["USB Serial Number"] as? String).map { identity($0) == identity(phone) }
            let selected = matches ?? selected
            let type = node["IOClass"] as? String ?? node["IOObjectClass"] as? String ?? ""
            let ncm = type.hasPrefix("AppleUSBNCM") && type.hasSuffix("Data") || ncm
            var names: [String] = []
            if selected, ncm, let name = node["BSD Name"] as? String { names.append(name) }
            for child in node["IORegistryEntryChildren"] as? [[String: Any]] ?? [] {
                names += collect(child, selected: selected, ncm: ncm)
            }
            return names
        }
        return tree.flatMap { collect($0, selected: false, ncm: false) }
    }
}
