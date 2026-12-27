/// Which simulators a scroll wheel works on.
///
/// `IndigoHIDMessageForScrollEvent` finds no service to land on from iOS 27:
/// it killed backboardd on 27.0 (#138), and on 27.2 it is accepted and moves
/// nothing. Until a service that takes it is found, those simulators have no
/// wheel, and a scroll is refused by name.
enum SimulatorWheel {
    /// `runtime` is the runtime's display name, "iOS 27.2". One the host
    /// didn't name, or another platform's, keeps its wheel.
    static func works(on runtime: String) -> Bool {
        let words = runtime.split(separator: " ")
        guard words.count == 2, words[0] == "iOS",
            let major = words[1].split(separator: ".").first.flatMap({ Int($0) })
        else { return true }
        return major < 27
    }
}
