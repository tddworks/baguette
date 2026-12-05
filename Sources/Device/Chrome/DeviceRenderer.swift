import Foundation
import Mockable

@Mockable
public protocol DeviceRenderer: Sendable {
    func render(scene: DeviceSceneDescription, camera: Device3DCamera, settings: RenderSettings, screenImage: Data) throws -> Data
}
