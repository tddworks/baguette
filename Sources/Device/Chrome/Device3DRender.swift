import Foundation
import ImageIO

/// One still of a device on its 3D model, and how it was posed.
public struct Device3DRender: Equatable, Sendable {
    public let png: Data
    /// The hinge's angle the model was posed at; nil for a device that
    /// doesn't fold, or a foldable whose hinge gave no reading.
    public let hingeDegrees: Double?
    /// The panel the picture is on; nil for a device that doesn't fold.
    public let litPanel: IntegratedPanel?

    public init(png: Data, hingeDegrees: Double?, litPanel: IntegratedPanel?) {
        self.png = png
        self.hingeDegrees = hingeDegrees
        self.litPanel = litPanel
    }
}

public extension Device {
    /// This device on its 3D model as it stands now, `screenImage` on its
    /// screen: a foldable posed at its hinge's angle, the picture on the
    /// panel it lights (`Hinge.litPanel`, which asks the device before the
    /// angle). The models and the renderer are the caller's — nothing here
    /// looks either up.
    func render3D(
        screenImage: Data,
        sourceSize: RenderDimensions,
        models: any DeviceModels,
        renderer: any DeviceRenderer,
        options: DeviceRenderOptions
    ) throws -> Device3DRender {
        guard let model = try model3D(choosing: options.model, in: models) else {
            throw DeviceModelError.noModelForDevice(kind.model)
        }
        // The car may have changed screens while its picture was captured:
        // CarPlay goes on a model only while the car has that model's screen.
        try requireCarScreen(of: model.definition)
        let hinge = model.definition.scene.fold == nil ? nil : try? require(.hinge)
        let degrees = hinge?.angle()?.degrees
        let lit = hinge?.litPanel
        let scene = try DeviceSceneDescription.describing(
            model: model, variants: options.variants, fit: options.fit, screenGlass: options.screenGlass,
            hingeDegrees: degrees, litPanel: lit)
        let settings = try RenderSettings(outputSize: options.outputSize(source: sourceSize), background: options.background)
        return Device3DRender(
            png: try renderer.render(
                scene: scene, camera: .at(options.rotation), settings: settings, screenImage: screenImage),
            hingeDegrees: degrees,
            litPanel: lit
        )
    }

    /// This device's live 3D scene: the model asked for by id, else its
    /// own, in the finish asked for. A foldable's hinge poses it as it moves.
    func sceneDescription(
        model id: DeviceModelID?, variants: [String: String], fit: DeviceScreenFit, screenGlass: Bool,
        in models: any DeviceModels
    ) throws -> DeviceSceneDescription {
        guard let model = try model3D(choosing: id, in: models) else {
            throw DeviceModelError.noModelForDevice(kind.model)
        }
        return try .describing(model: model, variants: variants, fit: fit, screenGlass: screenGlass)
    }

    /// The screen a one-shot 3D render captures: the plane the model asked
    /// for by id shows (the car's, settled, for a model that shows CarPlay),
    /// else the device's own — a foldable's lit panel, posed at its hinge by
    /// `render3D`.
    func screen3D(choosing id: DeviceModelID?, in models: any DeviceModels) throws -> any Screen {
        guard let id, let model = try model3D(choosing: id, in: models) else { return try require(.screen) }
        // A still waits for the car's dashboard to be drawn; a live screen
        // texture (`screenTexture`) shows it arriving.
        try requireCarScreen(of: model.definition)
        return try CaptureSource.of(model.definition).screen(on: self)
    }

    /// `render3D` with what the device's screen shows right now.
    func snapshot3D(
        models: any DeviceModels,
        renderer: any DeviceRenderer,
        options: DeviceRenderOptions
    ) async throws -> Device3DRender {
        let screen = try screen3D(choosing: options.model, in: models)
        let screenImage = try await ScreenSnapshot.capture(screen: screen, quality: 0.95)
        guard let sourceSize = RenderDimensions(image: screenImage) else {
            throw DeviceModelError.screenImageInvalid
        }
        return try render3D(
            screenImage: screenImage, sourceSize: sourceSize,
            models: models, renderer: renderer, options: options)
    }
}

public extension RenderDimensions {
    /// The pixel size of an encoded image; nil when it can't be read.
    init?(image: Data) {
        guard let source = CGImageSourceCreateWithData(image as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        self.init(width: width, height: height)
    }
}
