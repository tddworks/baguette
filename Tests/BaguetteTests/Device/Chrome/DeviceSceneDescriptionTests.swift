import Foundation
import Testing
@testable import Baguette
@testable import BaguetteDevice

/// What is in a 3D scene of a device: its model in a finish, posed at a
/// hinge angle and in the orientation a capture was taken in, the panel it
/// lights, how the screen picture sits on the mesh and whether glass lies over it.
@Suite("DeviceSceneDescription")
struct DeviceSceneDescriptionTests {

    @Test(arguments: [(0.0, IntegratedPanel.primary), (89.0, .primary), (90.0, .secondary), (130.0, .secondary), (180.0, .secondary)])
    func `should select the screen a saved fold pose lights`(angle: Double, panel: IntegratedPanel) throws {
        let scene = try Self.folded(angle: angle)
        #expect(scene.screenPanel == panel)
        #expect(scene.hingeDegrees == angle)
        #expect(scene.screenRotation == .quarter)
    }

    /// A capture is saved upright in the orientation it was taken in. The
    /// scene turns the image back to its panel's own buffer and rolls the
    /// model as the guest was held (`InterfaceRoll`), on top of the camera.
    @Test(arguments: [
        (180.0, DeviceOrientation.portrait, ScreenRotation.none, 90.0),
        (180.0, .landscapeLeft, .quarter, 0.0),
        (180.0, .portraitUpsideDown, .half, -90.0),
        (180.0, .landscapeRight, .threeQuarters, 180.0),
        (0.0, .portrait, .none, 0.0),
        (0.0, .landscapeLeft, .quarter, -90.0),
        (0.0, .portraitUpsideDown, .half, 180.0),
        (0.0, .landscapeRight, .threeQuarters, 90.0),
    ])
    func `should turn a capture's image by its orientation and roll a foldable upright`(
        angle: Double, orientation: DeviceOrientation, turn: ScreenRotation, roll: Double
    ) throws {
        let scene = try Self.folded(angle: angle, orientation: orientation)
        #expect(scene.screenRotation == turn)
        #expect(scene.upright(DeviceRotation(x: 5, y: 10, z: 20)) == DeviceRotation(x: 5, y: 10, z: 20 + roll))
    }

    @Test func `should roll an unfolded foldable for its inner screen and a phone like a cover`() throws {
        #expect(try Self.folded(angle: nil, orientation: .portrait).uprightRoll == 90)
        let phone = try DeviceSceneDescription.describing(
            model: Self.installed(), variants: [:], screenOrientation: .landscapeLeft
        )
        #expect(phone.screenRotation == .quarter)
        #expect(phone.uprightRoll == -90)
    }

    @Test func `should leave the image and model as they are when no orientation is given`() throws {
        let scene = try Self.folded(angle: 130, orientation: nil)
        #expect(scene.screenRotation == .none)
        #expect(scene.upright(DeviceRotation(x: 5, y: 10, z: 20)) == DeviceRotation(x: 5, y: 10, z: 20))
    }

    @Test(arguments: [-1.0, 181.0, Double.infinity, Double.nan])
    func `should reject invalid fold angles`(angle: Double) {
        #expect(throws: DeviceModelError.invalidHingeAngle) {
            _ = try Self.folded(angle: angle)
        }
    }

    @Test func `should reject a fold angle on a model that does not fold`() {
        #expect(throws: DeviceModelError.modelCannotFold("macbook")) {
            _ = try DeviceSceneDescription.describing(model: Self.installed(), variants: [:], hingeDegrees: 90)
        }
    }

    /// The glass layer is shaped for the inner screen; over a pose that
    /// lights the cover it floated beside the shut book.
    @Test(arguments: [(nil as Double?, true), (180, true), (90, true), (89, false), (0, false)])
    func `should composite screen glass over the inner screen only`(angle: Double?, glass: Bool) throws {
        let scene = try DeviceSceneDescription.describing(
            model: Self.installed(fold: Self.fold), variants: [:], screenGlass: true, hingeDegrees: angle
        )
        #expect(scene.rendersScreenGlass == glass)
    }

    /// SpringBoard can keep the cover lit at 100° after a slow fold; the
    /// picture goes on the panel the device lights, not the one 90° names.
    @Test func `should show the screen on the panel the device lights, not the one its angle suggests`() throws {
        let scene = try DeviceSceneDescription.describing(
            model: Self.installed(fold: Self.fold), variants: [:], hingeDegrees: 100, litPanel: .primary
        )
        #expect(scene.screenPanel == .primary)
        #expect(scene.hingeDegrees == 100)
    }

    @Test func `should keep the existing screen selection when no fold is given`() throws {
        #expect(try Self.folded(angle: nil).screenPanel == nil)
    }

    @Test func `should describe the model in the finish asked for and how its screen picture sits`() throws {
        let model = Self.installed()

        let scene = try DeviceSceneDescription.describing(model: model, variants: ["finish": "silver"], fit: .contain)

        #expect(scene.model == model)
        #expect(scene.variants.map(\.usdValue) == ["Silver"])
        #expect(scene.fit == .contain)
    }

    static let fold = DeviceModelFold(
        clip: "fold", shutTime: 5, coverMaterial: "Cover",
        coverTextureSize: RenderDimensions(width: 100, height: 200), openPoseDegrees: 130
    )

    private static func folded(
        angle: Double?, orientation: DeviceOrientation? = .landscapeLeft
    ) throws -> DeviceSceneDescription {
        try DeviceSceneDescription.describing(
            model: installed(fold: fold), variants: [:], hingeDegrees: angle, screenOrientation: orientation
        )
    }
}

/// How a render comes out: its size in pixels and what is behind the device.
@Suite("RenderSettings")
struct RenderSettingsTests {
    @Test func `should keep the output size and background asked for`() throws {
        let settings = try RenderSettings(outputSize: RenderDimensions(width: 1200, height: 900), background: .color("#112233"))
        #expect(settings.outputSize == RenderDimensions(width: 1200, height: 900))
        #expect(settings.background == .color("#112233"))
    }

    @Test func `should reject non-positive output dimensions`() {
        #expect(throws: DeviceModelError.invalidOutputSize) {
            _ = try RenderSettings(outputSize: RenderDimensions(width: 0, height: 900))
        }
    }

    @Test func `should reject an invalid background color`() {
        #expect(throws: DeviceModelError.invalidBackground("blue")) {
            _ = try RenderSettings(outputSize: RenderDimensions(width: 1200, height: 900), background: .color("blue"))
        }
    }
}

@Suite("Device3DCamera placement")
struct Device3DCameraPlacementTests {
    @Test func `should look from the rotation asked for at full size`() throws {
        #expect(try Device3DCamera.at(DeviceRotation(x: 18, y: -24, z: 0))
            == Device3DCamera(rotation: DeviceRotation(x: 18, y: -24, z: 0), zoom: 1))
    }

    @Test func `should reject a non-finite camera rotation`() {
        #expect(throws: DeviceModelError.invalidRotation) {
            _ = try Device3DCamera.at(DeviceRotation(x: .infinity, y: 0, z: 0))
        }
    }
}

extension DeviceSceneDescriptionTests {
    static func installed(fold: DeviceModelFold? = nil) -> InstalledDeviceModel {
        InstalledDeviceModel(
            definition: DeviceModelDefinition(
                schemaVersion: 1,
                id: "macbook",
                displayName: "MacBook",
                matches: DeviceModelMatches(),
                asset: DeviceModelAsset(file: "device.usdz", downloadURL: nil, sha256: nil),
                scene: DeviceModelScene(
                    rootNode: "Device",
                    screenNode: "Screen",
                    screenMaterial: "Screen",
                    nativeOrientation: .landscape,
                    textureSize: RenderDimensions(width: 3024, height: 1964),
                    usesScreenOverlay: false,
                    fold: fold
                ),
                variantSets: [
                    DeviceVariantSet(
                        id: "finish",
                        displayName: "Finish",
                        primPath: "/Device",
                        usdName: "Color",
                        default: "black",
                        choices: [
                            DeviceVariantChoice(
                                id: "black",
                                displayName: "Black",
                                usdValue: "Space_Black",
                                previewColor: nil
                            ),
                            DeviceVariantChoice(
                                id: "silver",
                                displayName: "Silver",
                                usdValue: "Silver",
                                previewColor: nil
                            )
                        ]
                    )
                ]
            ),
            directoryURL: URL(fileURLWithPath: "/models/macbook")
        )
    }
}

@Suite("ScreenQuadProjection attitude")
struct ScreenQuadProjectionAttitudeTests {
    @Test func `should project a quaternion pose identically to its euler twin`() {
        let corners = ScreenLocalCorners(
            topLeft: Vector3(x: -0.4, y: 0.9, z: 0.05),
            topRight: Vector3(x: 0.4, y: 0.9, z: 0.05),
            bottomRight: Vector3(x: 0.4, y: -0.9, z: 0.05),
            bottomLeft: Vector3(x: -0.4, y: -0.9, z: 0.05)
        )
        let half = 30.0 * Double.pi / 360
        let byEuler = ScreenQuadProjection.project(
            corners: corners, rotation: DeviceRotation(x: 0, y: 30, z: 0),
            distance: 5, fieldOfViewDegrees: 32, aspect: 1
        )
        let byAttitude = ScreenQuadProjection.project(
            corners: corners, attitude: Attitude(x: 0, y: sin(half), z: 0, w: cos(half)),
            distance: 5, fieldOfViewDegrees: 32, aspect: 1
        )
        for (a, b) in [(byEuler.topLeft, byAttitude.topLeft),
                       (byEuler.bottomRight, byAttitude.bottomRight)] {
            #expect(abs(a.u - b.u) < 0.0001)
            #expect(abs(a.v - b.v) < 0.0001)
        }
    }
}
