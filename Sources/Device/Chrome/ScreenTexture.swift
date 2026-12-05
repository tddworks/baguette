import Foundation
import IOSurface

/// What feeds a 3D model's screen texture — the live picture on its screen
/// mesh — and where touches on it land.
public enum ScreenTextureSource {
    /// One live screen: the device's own, or the car's on a model that shows CarPlay.
    /// `input` is nil for a screen that takes no touches.
    case screen(any Screen, input: Abilities?)
    /// A foldable: each panel on its own screen of the book, the hinge
    /// posing it; touches go to whichever panel the hinge lights.
    case foldable(unfolded: any Screen, cover: any Screen, hinge: any Hinge, input: Abilities)
}

public extension Device {
    /// For a model that shows CarPlay, the car must already have the model's
    /// screen: a stream shows the car as it is and never changes its screen
    /// (`CarPlay.choose(screen:)` does). Nothing for any other model.
    func requireCarScreen(of model: DeviceModelDefinition) throws {
        guard let wanted = model.carScreen else { return }
        guard try require(.carPlay).screen == wanted else { throw CarScreenError.notChosen(wanted) }
    }

    /// What feeds `model`'s screen texture on this device: both panels of a
    /// foldable model, the car — attached with the model's car screen — for a
    /// model that shows CarPlay, else the device's own screen.
    func screenTexture(for model: DeviceModelDefinition) throws -> ScreenTextureSource {
        if model.scene.fold != nil {
            let displays = try require(.displays)
            let hinge = try require(.hinge)
            return .foldable(
                unfolded: displays.panel(.secondary).screen(), cover: displays.panel(.primary).screen(),
                hinge: hinge, input: .input(of: name, all: LitPanelInput(displays: displays, hinge: hinge)))
        }
        try requireCarScreen(of: model)
        let bound = try CaptureSource.of(model).bind(to: self)
        guard let wanted = model.carScreen else { return .screen(bound.screen, input: bound.input) }
        // Another viewer may switch the car's screen while this one watches;
        // the model then shows nothing rather than the wrong picture.
        return .screen(ModelCarPlayScreen(source: bound.screen, carPlay: try require(.carPlay), wanted: wanted),
                       input: bound.input)
    }
}

/// CarPlay as a model that shows it sees it: the car's picture, passed on
/// only while the car still has the model's screen.
final class ModelCarPlayScreen: Screen, @unchecked Sendable {
    private let source: any Screen
    private let carPlay: any CarPlay
    private let wanted: CarScreen

    init(source: any Screen, carPlay: any CarPlay, wanted: CarScreen) {
        self.source = source
        self.carPlay = carPlay
        self.wanted = wanted
    }

    func start(onFrame: @escaping @Sendable (IOSurface) -> Void) throws {
        try source.start { [carPlay, wanted] surface in
            if carPlay.screen == wanted { onFrame(surface) }
        }
    }

    func stop() { source.stop() }
}
