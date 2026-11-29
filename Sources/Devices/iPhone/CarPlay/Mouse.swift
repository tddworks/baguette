import Mockable

/// The Mac's pointer, driven on CarPlay Simulator's behalf: each event goes
/// to the car's window, and the pointer and the frontmost app are given
/// back once a press lifts.
@Mockable
protocol Mouse: Sendable {
    func perform(_ events: [MouseEvent]) -> Bool
}
