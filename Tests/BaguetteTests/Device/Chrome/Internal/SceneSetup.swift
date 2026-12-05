import Foundation
@testable import BaguetteDevice

/// A scene description, a camera and render settings built in one call, the
/// way the RealityKit tests describe what they render. Test scaffolding only:
/// production code builds the three values where each one belongs.
struct SceneSetup {
    let scene: DeviceSceneDescription
    let camera: Device3DCamera
    let settings: RenderSettings

    static func build(
        model: InstalledDeviceModel,
        variants: [String: String],
        rotation: DeviceRotation,
        outputSize: RenderDimensions,
        fit: DeviceScreenFit = .cover,
        background: DeviceRenderBackground = .transparent,
        screenGlass: Bool = false,
        hingeDegrees: Double? = nil,
        screenOrientation: DeviceOrientation? = nil,
        litPanel: IntegratedPanel? = nil
    ) throws -> SceneSetup {
        SceneSetup(
            scene: try .describing(
                model: model, variants: variants, fit: fit, screenGlass: screenGlass,
                hingeDegrees: hingeDegrees, screenOrientation: screenOrientation, litPanel: litPanel),
            camera: try .at(rotation),
            settings: try RenderSettings(outputSize: outputSize, background: background))
    }
}

extension RealityKitDeviceScene {
    convenience init(_ setup: SceneSetup, prototypes: DeviceModelPrototypes = .shared) throws {
        try self.init(scene: setup.scene, camera: setup.camera, settings: setup.settings, prototypes: prototypes)
    }
}

extension DeviceRenderer {
    func render(_ setup: SceneSetup, screenImage: Data) throws -> Data {
        try render(scene: setup.scene, camera: setup.camera, settings: setup.settings, screenImage: screenImage)
    }
}
