import CoreVideo
import Foundation
import HTTPTypes
import IOSurface
import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDevice

/// `render-3d.png` on a model of what CarPlay is shown on, as the router answers it.
@Suite("Serve router: 3D render of CarPlay")
struct Render3DRouterTests {

    private static let homeView = InstalledDeviceModel(
        definition: DeviceModelDefinition(
            schemaVersion: 1, id: "homeview", displayName: "HomeView", matches: DeviceModelMatches(),
            asset: DeviceModelAsset(file: "device.usdz", downloadURL: nil, sha256: nil),
            scene: DeviceModelScene(
                rootNode: "Root", screenNode: "Screen", screenMaterial: "Screen", nativeOrientation: .portrait,
                textureSize: RenderDimensions(width: 1088, height: 1088), usesScreenOverlay: false,
                carScreen: DeviceModelCarScreen(physicalWidthMm: 125, safeInset: 44)),
            variantSets: []),
        directoryURL: URL(fileURLWithPath: "/models/homeview"))

    private static func models() -> MockDeviceModels {
        let models = MockDeviceModels()
        given(models).find(id: .value(DeviceModelID("homeview"))).willReturn(homeView)
        return models
    }

    private static func renderer() -> MockDeviceRenderer {
        let renderer = MockDeviceRenderer()
        given(renderer).render(scene: .any, camera: .any, settings: .any, screenImage: .any).willReturn(Data("RENDERED".utf8))
        return renderer
    }

    /// A phone with CarPlay and no screen of its own: whatever is rendered
    /// can only have come from the car.
    private static func carOnly(screen carScreen: CarScreen) throws -> any Devices {
        let surface = try #require(IOSurface(properties: [
            .width: 4, .height: 4, .bytesPerElement: 4, .bytesPerRow: 16,
            .pixelFormat: kCVPixelFormatType_32BGRA, .allocSize: 64,
        ]))
        let screen = MockScreen()
        given(screen).start(onFrame: .any).willProduce { onFrame in onFrame(surface) }
        given(screen).stop().willReturn(())
        let display = MockDisplay()
        given(display).resolve().willReturn(DisplayBinding(
            kind: .carPlay, connectedScreenId: 0, portName: "car", size: Size(width: 4, height: 4)))
        given(display).screen().willReturn(screen)
        let carPlay = MockCarPlay()
        given(carPlay).screen.willReturn(carScreen)
        given(carPlay).attach().willReturn(())
        given(carPlay).settle().willReturn(())
        given(carPlay).display.willReturn(display)
        return routeDevices { $0.register(.carPlay) { carPlay } }
    }

    @Test func `should render the car's screen on the model asked for when it shows CarPlay`() async throws {
        let devices = try Self.carOnly(screen: try #require(Self.homeView.definition.carScreen))
        try await InProcessServer(devices: devices, models: Self.models(), deviceRenderer: Self.renderer()).test { client in
            let response = try await client.send(.post, "/devices/U/render-3d.png", body: #"{"model":"homeview"}"#)
            #expect(response.status == .ok)
            #expect(response.text == "RENDERED")
        }
    }

    @Test func `should refuse a model that shows CarPlay when the car does not have its screen`() async throws {
        let devices = try Self.carOnly(screen: .standard)
        try await InProcessServer(devices: devices, models: Self.models(), deviceRenderer: Self.renderer()).test { client in
            let response = try await client.send(.post, "/devices/U/render-3d.png", body: #"{"model":"homeview"}"#)
            #expect(response.status == .unprocessableContent)
            #expect(response.text.contains("1088×1088"))
        }
    }
}

/// A phone with no model of its own picks one: the choices never include a
/// model that shows CarPlay, which supplies a screen for the car, not the phone.
@Suite("Serve router: 3D model choices")
struct Model3DChoicesRouterTests {
    @Test func `should offer a phone with no model of its own every model but those that show CarPlay`() async throws {
        let iPhone = InstalledDeviceModel(
            definition: try DeviceModelDefinition.parsing(json: DeviceModelDefinitionTests.macBook),
            directoryURL: URL(fileURLWithPath: "/models/iphone"))
        let homeView = InstalledDeviceModel(
            definition: DeviceModelDefinition(
                schemaVersion: 1, id: "homeview", displayName: "HomeView", matches: DeviceModelMatches(),
                asset: DeviceModelAsset(file: "device.usdz", downloadURL: nil, sha256: nil),
                scene: DeviceModelScene(
                    rootNode: "Root", screenNode: "Screen", screenMaterial: "Screen", nativeOrientation: .portrait,
                    textureSize: RenderDimensions(width: 1088, height: 1088), usesScreenOverlay: false,
                    carScreen: DeviceModelCarScreen(physicalWidthMm: 125, safeInset: 44)),
                variantSets: []),
            directoryURL: URL(fileURLWithPath: "/models/homeview"))
        let models = MockDeviceModels()
        given(models).match(hardware: .any).willReturn(nil)
        given(models).match(deviceType: .any, deviceName: .any).willReturn(nil)
        given(models).all().willReturn([iPhone, homeView])
        let phone = MockDevice()
        given(phone).id.willReturn("P")
        given(phone).name.willReturn("han's iPhone")
        given(phone).state.willReturn(.ready)
        given(phone).kind.willReturn(DeviceKind(platform: .iOS, reality: .physical, model: "iPhone", hardware: "iPhone14,3"))
        given(phone).abilities.willReturn(Abilities(device: "han's iPhone"))
        let devices = MockDevices()
        given(devices).all.willReturn([phone])
        given(devices).find(id: .any).willProduce { $0 == "P" ? phone : nil }

        try await InProcessServer(devices: devices, models: models).test { client in
            let response = try await client.send(.get, "/devices/P/3d-model.json")
            let choices = (response.json["models"] as? [[String: Any]])?.compactMap { $0["id"] as? String }
            #expect(choices == ["macbook-pro-14-inch"])
        }
    }
}

/// The car's screen on the receiver route: which models' screens the car
/// takes, which one it has, and choosing one.
@Suite("Serve router: CarPlay screens")
struct CarPlayScreensRouterTests {
    static let homeViewScreen = CarScreen(width: 1088, height: 1088, physicalWidthMm: 125, safeInset: 44)

    private final class Chosen: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [CarScreen] = []
        var screens: [CarScreen] { lock.withLock { stored } }
        func record(_ screen: CarScreen) { lock.withLock { stored.append(screen) } }
    }

    private static func devices(takes: Bool, has screen: CarScreen = .standard, chosen: Chosen = Chosen()) -> any Devices {
        let carPlay = MockCarPlay()
        given(carPlay).receivers.willReturn([.native, .simulator])
        given(carPlay).receiver.willReturn(.native)
        given(carPlay).identityDirectory.willReturn(nil)
        given(carPlay).takes(.any).willReturn(takes)
        given(carPlay).screen.willReturn(screen)
        given(carPlay).choose(screen: .any).willProduce { chosen.record($0) }
        return routeDevices { $0.register(.carPlay) { carPlay } }
    }

    private static func models() -> MockDeviceModels {
        let homeView = InstalledDeviceModel(
            definition: DeviceModelDefinition(
                schemaVersion: 1, id: "homeview", displayName: "HomeView", matches: DeviceModelMatches(),
                asset: DeviceModelAsset(file: "device.usdz", downloadURL: nil, sha256: nil),
                scene: DeviceModelScene(
                    rootNode: "Root", screenNode: "Screen", screenMaterial: "Screen", nativeOrientation: .portrait,
                    textureSize: RenderDimensions(width: 1088, height: 1088), usesScreenOverlay: false,
                    carScreen: DeviceModelCarScreen(physicalWidthMm: 125, safeInset: 44)),
                variantSets: []),
            directoryURL: URL(fileURLWithPath: "/models/homeview"))
        let models = MockDeviceModels()
        given(models).all().willReturn([homeView])
        return models
    }

    @Test func `should offer the screens of the models that show CarPlay when the car takes them`() async throws {
        try await InProcessServer(devices: Self.devices(takes: true), models: Self.models()).test { client in
            let response = try await client.send(.get, "/devices/U/carplay-receiver")
            #expect(response.json["screens"] as? [[String: String]] == [["id": "homeview", "displayName": "HomeView"]])
            #expect(response.json["screen"] is NSNull)
        }
    }

    @Test func `should offer no screen when the car's screen is its own`() async throws {
        try await InProcessServer(devices: Self.devices(takes: false), models: Self.models()).test { client in
            let response = try await client.send(.get, "/devices/U/carplay-receiver")
            #expect((response.json["screens"] as? [Any])?.isEmpty == true)
        }
    }

    @Test func `should say which model's screen the car has`() async throws {
        let devices = Self.devices(takes: true, has: Self.homeViewScreen)
        try await InProcessServer(devices: devices, models: Self.models()).test { client in
            let response = try await client.send(.get, "/devices/U/carplay-receiver")
            #expect(response.json["screen"] as? String == "homeview")
        }
    }

    @Test func `should tell the car the screen of the model chosen`() async throws {
        let chosen = Chosen()
        try await InProcessServer(devices: Self.devices(takes: true, chosen: chosen), models: Self.models()).test { client in
            let response = try await client.send(.post, "/devices/U/carplay-receiver", body: #"{"screen":"homeview"}"#)
            #expect(response.status == .ok)
        }
        #expect(chosen.screens == [Self.homeViewScreen])
    }

    @Test func `should tell the car the standard screen when none is chosen`() async throws {
        let chosen = Chosen()
        try await InProcessServer(devices: Self.devices(takes: true, chosen: chosen), models: Self.models()).test { client in
            let response = try await client.send(.post, "/devices/U/carplay-receiver", body: #"{"screen":null}"#)
            #expect(response.status == .ok)
        }
        #expect(chosen.screens == [.standard])
    }

    @Test func `should refuse a screen no installed model supplies`() async throws {
        let chosen = Chosen()
        try await InProcessServer(devices: Self.devices(takes: true, chosen: chosen), models: Self.models()).test { client in
            let response = try await client.send(.post, "/devices/U/carplay-receiver", body: #"{"screen":"ghost"}"#)
            #expect(response.status == .badRequest)
        }
        #expect(chosen.screens.isEmpty)
    }
}
