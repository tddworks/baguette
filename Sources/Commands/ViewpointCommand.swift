import ArgumentParser
import BaguetteDevice
import BaguetteDeviceFamilies
import Foundation

/// `baguette viewpoint --udid <UDID> [--yaw °] [--pitch °] [--x m] [--y m] [--z m]`
///
/// Puts a Vision Pro wearer's head at a pose — Device Hub's camera, from a
/// script. Each run is its own process with no memory of the last pose, so
/// the pose is absolute: nothing given is the default view. Drags that move
/// on from where the head is (Free Look, Pan, Orbit, Dolly) are the
/// `viewpoint` gesture, through `serve` or `input`.
struct ViewpointCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "viewpoint",
        abstract: "Put a Vision Pro wearer's head at a pose (Device Hub's camera)"
    )

    @OptionGroup var options: DeviceOption

    @Option(help: "Degrees turned left from straight ahead; negative turns right.")
    var yaw: Double = 0
    @Option(help: "Degrees tilted up; negative looks down. Held within ±89.")
    var pitch: Double = 0
    @Option(help: "Metres to the right of the default view.")
    var x: Double = 0
    @Option(help: "Metres above the default view.")
    var y: Double = 0
    @Option(help: "Metres behind the default view; negative steps forward.")
    var z: Double = 0

    func run() async throws {
        let device = try options.device()
        let viewpoint = try orExit { try device.require(.viewpoint) }
        let pose = HeadPose(position: Vector3(x: x, y: y, z: z), yaw: yaw, pitch: pitch)
        guard viewpoint.place(pose) else {
            tell("viewpoint not sent to \(device.name)")
            throw ExitCode.failure
        }
        let at = pose.position
        tell("\(device.name) looks from x \(at.x) y \(at.y) z \(at.z), yaw \(pose.yaw)° pitch \(pose.pitch)°")
    }
}
