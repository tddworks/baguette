import BaguetteDevice
import Foundation

/// A button on a Siri Remote: its usage, down, held, up, on the remote's
/// service.
struct RemoteButton: Button {
    let name: String
    let usage: HIDUsage
    let connection: IndigoConnection
    var placement: Placement { .remote }

    func press(holding hold: Hold) -> Bool {
        connection.press(usage, named: name, holding: hold, on: SiriRemote.target)
    }
}

