import Foundation

public struct DeviceRotation: Equatable, Sendable, Codable {
    public let x: Double
    public let y: Double
    public let z: Double

    public static let zero = DeviceRotation(x: 0, y: 0, z: 0)

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }
}

public enum ScreenRotation: Int, CaseIterable, Sendable {
    case none = 0
    case quarter = 90
    case half = 180
    case threeQuarters = 270

    public var swapsDimensions: Bool { self == .quarter || self == .threeQuarters }

    /// The counterclockwise turn from an upright capture taken in
    /// `orientation` back to its panel's own buffer: a quarter turn per
    /// step of the interface cycle from portrait, on either panel.
    public init(capturedIn orientation: DeviceOrientation?) {
        switch orientation {
        case .landscapeLeft?: self = .quarter
        case .portraitUpsideDown?: self = .half
        case .landscapeRight?: self = .threeQuarters
        case .portrait?, nil: self = .none
        }
    }
}

public enum DeviceScreenFit: String, Equatable, Sendable, Codable {
    case cover
    case contain
    case stretch
}

public enum DeviceRenderBackground: Equatable, Sendable {
    case transparent
    case color(String)
}

/// How a render comes out: its size in pixels and what is behind the device.
public struct RenderSettings: Equatable, Sendable {
    public let outputSize: RenderDimensions
    public let background: DeviceRenderBackground

    public init(outputSize: RenderDimensions, background: DeviceRenderBackground = .transparent) throws {
        guard outputSize.width > 0, outputSize.height > 0 else {
            throw DeviceModelError.invalidOutputSize
        }
        if case .color(let color) = background {
            guard color.range(of: #"^#[0-9A-Fa-f]{6}$"#, options: .regularExpression) != nil else {
                throw DeviceModelError.invalidBackground(color)
            }
        }
        self.outputSize = outputSize
        self.background = background
    }
}

public extension Device3DCamera {
    /// A camera looking from `rotation` at full size; a rotation that isn't
    /// finite is refused.
    static func at(_ rotation: DeviceRotation) throws -> Device3DCamera {
        guard rotation.x.isFinite, rotation.y.isFinite, rotation.z.isFinite else {
            throw DeviceModelError.invalidRotation
        }
        return Device3DCamera(rotation: rotation, zoom: 1)
    }
}

/// What is in a 3D scene of a device — the scene description a renderer
/// draws, beside where it is seen from (`Device3DCamera`) and how the
/// picture comes out (`RenderSettings`): the model in its finish, posed at
/// a hinge angle and in the orientation a capture was taken in, the panel
/// it lights, how the screen picture sits on the screen mesh, and whether a
/// cover glass lies over it.
public struct DeviceSceneDescription: Equatable, Sendable {
    public let model: InstalledDeviceModel
    public let variants: [DeviceVariantSelection]
    public let fit: DeviceScreenFit
    /// Composite a reflective cover-glass layer over the screen. Off by
    /// default so automation screenshots stay pixel-stable.
    public let screenGlass: Bool
    public let hingeDegrees: Double?
    /// The interface orientation a saved capture was taken in. With it the
    /// image turns back to its panel's buffer and the model rolls to stand
    /// the capture upright (`uprightRoll`); without it neither happens.
    public let screenOrientation: DeviceOrientation?
    /// The panel a live foldable says it lights (`Hinge.litPanel`). The
    /// angle only suggests one — SpringBoard can keep the cover lit at
    /// 100° after a slow fold — so when the device has said, the picture
    /// goes there; a pose with no device behind it goes by the angle.
    public let litPanel: IntegratedPanel?
    /// Degrees about the view axis that stand a capture taken in
    /// `screenOrientation` upright, on top of any camera.
    public let uprightRoll: Double

    public var screenPanel: IntegratedPanel? {
        litPanel ?? hingeDegrees.map { HingeAngle(degrees: $0).litPanel }
    }

    public var screenRotation: ScreenRotation {
        ScreenRotation(capturedIn: screenOrientation)
    }

    /// The glass layer is shaped for the inner screen and is left out when
    /// a pose lights the cover, where it would float beside the shut book.
    public var rendersScreenGlass: Bool {
        screenGlass && screenPanel != .primary
    }

    /// `rotation` with the roll that stands the capture upright.
    public func upright(_ rotation: DeviceRotation) -> DeviceRotation {
        DeviceRotation(x: rotation.x, y: rotation.y, z: rotation.z + uprightRoll)
    }

    public static func describing(
        model: InstalledDeviceModel,
        variants: [String: String],
        fit: DeviceScreenFit = .cover,
        screenGlass: Bool = false,
        hingeDegrees: Double? = nil,
        screenOrientation: DeviceOrientation? = nil,
        litPanel: IntegratedPanel? = nil
    ) throws -> DeviceSceneDescription {
        if let hingeDegrees {
            guard model.definition.scene.fold != nil else {
                throw DeviceModelError.modelCannotFold(model.definition.id.rawValue)
            }
            guard hingeDegrees.isFinite, (0...180).contains(hingeDegrees) else {
                throw DeviceModelError.invalidHingeAngle
            }
        }
        // A foldable left at its rest pose lies flat, its inner screen lit;
        // a phone's one panel turns like a cover.
        let folds = model.definition.scene.fold != nil
        let deviceLit = folds ? litPanel : nil
        let rollPanel = !folds
            ? IntegratedPanel.primary
            : deviceLit ?? HingeAngle(degrees: hingeDegrees ?? 180).litPanel
        return DeviceSceneDescription(
            model: model,
            variants: try model.definition.resolveVariants(variants),
            fit: fit,
            screenGlass: screenGlass,
            hingeDegrees: hingeDegrees,
            screenOrientation: screenOrientation,
            litPanel: deviceLit,
            uprightRoll: screenOrientation.map { InterfaceRoll.degrees($0, litPanel: rollPanel) } ?? 0
        )
    }

    public init(
        model: InstalledDeviceModel, variants: [DeviceVariantSelection], fit: DeviceScreenFit = .cover,
        screenGlass: Bool = false, hingeDegrees: Double? = nil, screenOrientation: DeviceOrientation? = nil,
        litPanel: IntegratedPanel? = nil, uprightRoll: Double = 0
    ) {
        self.model = model
        self.variants = variants
        self.fit = fit
        self.screenGlass = screenGlass
        self.hingeDegrees = hingeDegrees
        self.screenOrientation = screenOrientation
        self.litPanel = litPanel
        self.uprightRoll = uprightRoll
    }
}
