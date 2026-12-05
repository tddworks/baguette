import IOSurface
import CoreVideo
import Foundation
import Mockable
import Testing
@testable import BaguetteDevice

/// What feeds a 3D model's screen texture on a device: the device's own
/// screen, a foldable's two panels, or the car's screen for a model that
/// shows CarPlay — and where touches on it land.
@Suite("Screen texture")
struct ScreenTextureTests {

    private static func model(fold: DeviceModelFold? = nil, carScreen: DeviceModelCarScreen? = nil) -> DeviceModelDefinition {
        DeviceModelDefinition(
            schemaVersion: 1, id: "model", displayName: "Model", matches: DeviceModelMatches(),
            asset: DeviceModelAsset(file: "device.usdz", downloadURL: nil, sha256: nil),
            scene: DeviceModelScene(
                rootNode: "Root", screenNode: "Screen", screenMaterial: "Screen", nativeOrientation: .portrait,
                textureSize: RenderDimensions(width: 1088, height: 1088), usesScreenOverlay: false,
                fold: fold, carScreen: carScreen),
            variantSets: [])
    }

    private static func device(_ register: (inout Abilities) -> Void) -> MockDevice {
        var abilities = Abilities(device: "iPhone")
        register(&abilities)
        let device = MockDevice()
        given(device).abilities.willReturn(abilities)
        given(device).name.willReturn("iPhone")
        given(device).state.willReturn(.ready)
        return device
    }

    @Test func `should feed the screen texture from the device's own screen on a model of the device`() throws {
        let own = MockScreen()
        let device = Self.device { $0.register(.screen) { own } }

        guard case .screen(let screen, _) = try device.screenTexture(for: Self.model()) else {
            Issue.record("expected one screen"); return
        }
        #expect(screen as AnyObject === own)
    }

    @Test func `should feed the screen texture from the car on a model that shows CarPlay`() throws {
        let carScreen = MockScreen()
        given(carScreen).start(onFrame: .any).willReturn(())
        let display = MockDisplay()
        given(display).resolve().willReturn(DisplayBinding(
            kind: .carPlay, connectedScreenId: 0, portName: "car", size: Size(width: 1088, height: 1088)))
        given(display).screen().willReturn(carScreen)
        given(display).input().willReturn(InputMocks())
        let model = Self.model(carScreen: DeviceModelCarScreen(physicalWidthMm: 125, safeInset: 44))
        let carPlay = MockCarPlay()
        given(carPlay).screen.willReturn(model.carScreen!)
        given(carPlay).attach().willReturn(())
        given(carPlay).display.willReturn(display)
        let device = Self.device { $0.register(.carPlay) { carPlay } }

        guard case .screen(let screen, let input) = try device.screenTexture(for: model) else {
            Issue.record("expected one screen"); return
        }
        try screen.start { _ in }
        verify(carScreen).start(onFrame: .any).called(1)
        #expect(input != nil)
    }

    @Test func `should refuse CarPlay in a model when the car's screen is not the model's`() {
        let model = Self.model(carScreen: DeviceModelCarScreen(physicalWidthMm: 125, safeInset: 44))
        let carPlay = MockCarPlay()
        given(carPlay).screen.willReturn(.standard)
        let device = Self.device { $0.register(.carPlay) { carPlay } }

        #expect(throws: CarScreenError.notChosen(model.carScreen!)) { try device.screenTexture(for: model) }
        verify(carPlay).attach().called(0)
    }

    @Test func `should feed a foldable model's screen textures from both panels`() throws {
        let cover = MockDisplay(), unfolded = MockDisplay()
        let coverScreen = MockScreen(), unfoldedScreen = MockScreen()
        given(cover).screen().willReturn(coverScreen)
        given(unfolded).screen().willReturn(unfoldedScreen)
        given(cover).input().willReturn(InputMocks())
        given(unfolded).input().willReturn(InputMocks())
        let displays = MockDisplays()
        given(displays).panel(.value(.primary)).willReturn(cover)
        given(displays).panel(.value(.secondary)).willReturn(unfolded)
        let hinge = MockHinge()
        given(hinge).presentingPanel().willReturn(nil)
        given(hinge).angle().willReturn(nil)
        let device = Self.device {
            $0.register(.displays) { displays }
            $0.register(.hinge) { hinge }
        }
        let model = Self.model(fold: DeviceModelFold(
            clip: "fold", shutTime: 1, coverMaterial: "Cover",
            coverTextureSize: RenderDimensions(width: 100, height: 200), openPoseDegrees: 150))

        guard case .foldable(let shownUnfolded, let shownCover, let shownHinge, _) = try device.screenTexture(for: model)
        else { Issue.record("expected both panels"); return }
        #expect(shownUnfolded as AnyObject === unfoldedScreen)
        #expect(shownCover as AnyObject === coverScreen)
        #expect(shownHinge as AnyObject === hinge)
    }

    @Test func `should refuse a foldable model when the device does not fold`() {
        let device = Self.device { $0.register(.screen) { MockScreen() } }
        let model = Self.model(fold: DeviceModelFold(
            clip: "fold", shutTime: 1, coverMaterial: "Cover",
            coverTextureSize: RenderDimensions(width: 100, height: 200), openPoseDegrees: 150))

        #expect(throws: DeviceError.self) { try device.screenTexture(for: model) }
    }

    @Test func `should show no picture from the car once its screen is no longer the model's`() throws {
        let model = Self.model(carScreen: DeviceModelCarScreen(physicalWidthMm: 125, safeInset: 44))
        let car = CarState(screen: model.carScreen!)
        let source = MockScreen(), delivered = Delivered()
        given(source).start(onFrame: .any).willProduce { onFrame in delivered.feed = onFrame }
        let display = MockDisplay()
        given(display).resolve().willReturn(DisplayBinding(
            kind: .carPlay, connectedScreenId: 0, portName: "car", size: Size(width: 1088, height: 1088)))
        given(display).screen().willReturn(source)
        given(display).input().willReturn(InputMocks())
        let carPlay = MockCarPlay()
        given(carPlay).screen.willProduce { car.screen }
        given(carPlay).attach().willReturn(())
        given(carPlay).display.willReturn(display)
        let device = Self.device { $0.register(.carPlay) { carPlay } }
        guard case .screen(let screen, _) = try device.screenTexture(for: model) else {
            Issue.record("expected one screen"); return
        }
        try screen.start { _ in delivered.count += 1 }

        delivered.feed?(Self.picture())
        car.screen = .standard
        delivered.feed?(Self.picture())

        #expect(delivered.count == 1)
    }

    private final class CarState: @unchecked Sendable {
        private let lock = NSLock()
        private var current: CarScreen
        init(screen: CarScreen) { current = screen }
        var screen: CarScreen {
            get { lock.withLock { current } }
            set { lock.withLock { current = newValue } }
        }
    }

    private final class Delivered: @unchecked Sendable {
        var feed: (@Sendable (IOSurface) -> Void)?
        var count = 0
    }

    private static func picture() -> IOSurface {
        IOSurface(properties: [
            .width: 4, .height: 4, .bytesPerElement: 4, .bytesPerRow: 16,
            .pixelFormat: kCVPixelFormatType_32BGRA, .allocSize: 64,
        ])!
    }
}
