import Foundation
import Mockable
import Testing
@testable import Baguette
@testable import BaguetteDevice

/// How a device looks: its chrome found by its model, and — on a
/// foldable — the panel its hinge lights.
@Suite("How a device looks")
struct HowADeviceLooksTests {

    private func device(model: String, hinge: (any Hinge)? = nil) -> MockDevice {
        var abilities = Abilities(device: model)
        if let hinge { abilities.register(.hinge) { hinge } }
        let device = MockDevice()
        given(device).name.willReturn(model)
        given(device).state.willReturn(.ready)
        given(device).kind.willReturn(DeviceKind(platform: .iOS, reality: .simulated, model: model))
        given(device).abilities.willReturn(abilities)
        return device
    }

    private func duo(angle: HingeAngle?) -> (MockDevice, MockChromes) {
        let hinge = MockHinge()
        given(hinge).angle().willReturn(angle)
        given(hinge).presentingPanel().willReturn(nil)
        let chromes = MockChromes()
        given(chromes).panels(forDeviceName: .value("iPhone Duo")).willReturn([.primary, .secondary])
        return (device(model: "iPhone Duo", hinge: hinge), chromes)
    }

    @Test func `should light a foldable's cover when it is folded`() {
        let (duo, chromes) = duo(angle: HingeAngle(degrees: 3))
        #expect(duo.litPanel(in: chromes) == .primary)
    }

    @Test func `should light a foldable's unfolded panel when it is open`() {
        let (duo, chromes) = duo(angle: HingeAngle(degrees: 130))
        #expect(duo.litPanel(in: chromes) == .secondary)
    }

    @Test func `should light the cover when the hinge gives no reading`() {
        let (duo, chromes) = duo(angle: nil)
        #expect(duo.litPanel(in: chromes) == .primary)
    }

    @Test func `should never ask the hinge of a device with one panel`() {
        let chromes = MockChromes()
        given(chromes).panels(forDeviceName: .any).willReturn([.primary])
        #expect(device(model: "iPhone 17 Pro").litPanel(in: chromes) == .primary)
    }

    @Test func `should find a device's chrome by its model, the lit panel's on a foldable`() {
        let (duo, chromes) = duo(angle: HingeAngle(degrees: 130))
        let unfolded = DeviceChromeAssets(
            chrome: DeviceChrome(
                identifier: "phone14",
                screenInsets: Insets(top: 0, left: 0, bottom: 0, right: 0),
                outerCornerRadius: 0, buttons: [],
                compositeImageName: "X"
            ),
            composite: ChromeImage(data: Data(), size: Size(width: 1, height: 1))
        )
        given(chromes).assets(forDeviceName: .value("iPhone Duo"), panel: .value(.secondary)).willReturn(unfolded)

        #expect(duo.chrome(in: chromes)?.chrome.identifier == "phone14")
    }

    // MARK: - its 3D model

    @Test func `should find a phone's 3D model by its hardware id first`() throws {
        let models = MockDeviceModels()
        given(models).match(hardware: .value("iPhone19,7")).willReturn(nil)
        given(models).match(deviceType: .any, deviceName: .any).willReturn(nil)
        let phone = MockDevice()
        given(phone).name.willReturn("Test iPhone")
        given(phone).kind.willReturn(DeviceKind(platform: .iOS, reality: .physical, model: "iPhone 18 Pro Max", hardware: "iPhone19,7"))

        _ = try phone.model3D(in: models)

        verify(models).match(hardware: .value("iPhone19,7")).called(1)
    }

    @Test func `should find a simulator's 3D model by its model, then by its name`() throws {
        let models = MockDeviceModels()
        given(models).match(deviceType: .any, deviceName: .any).willReturn(nil)
        let sim = MockDevice()
        given(sim).name.willReturn("my clone")
        given(sim).kind.willReturn(DeviceKind(platform: .iOS, reality: .simulated, model: "iPhone 17 Pro"))

        _ = try sim.model3D(in: models)

        verify(models).match(hardware: .any).called(0)
        verify(models).match(deviceType: .value("iPhone 17 Pro"), deviceName: .value("iPhone 17 Pro")).called(1)
        verify(models).match(deviceType: .value("iPhone 17 Pro"), deviceName: .value("my clone")).called(1)
    }

    @Test func `should show the 3D model asked for by id rather than the device's own`() throws {
        let models = MockDeviceModels()
        let homeView = InstalledDeviceModel(
            definition: try DeviceModelDefinition.parsing(json: DeviceModelDefinitionTests.macBook),
            directoryURL: URL(fileURLWithPath: "/models/homeview"))
        given(models).find(id: .value(DeviceModelID("homeview"))).willReturn(homeView)
        let phone = MockDevice()

        #expect(try phone.model3D(choosing: DeviceModelID("homeview"), in: models) == homeView)
        verify(models).match(hardware: .any).called(0)
    }

    @Test func `should refuse a 3D model asked for by id when none is installed`() {
        let models = MockDeviceModels()
        given(models).find(id: .any).willReturn(nil)

        #expect(throws: DeviceModelError.modelNotFound("homeview")) {
            try MockDevice().model3D(choosing: DeviceModelID("homeview"), in: models)
        }
    }

    @Test func `should offer the models that show CarPlay when the device has CarPlay`() throws {
        let (models, _, homeView) = try Self.installed()
        let carPlay = MockCarPlay()
        given(carPlay).takes(.any).willReturn(true)
        var abilities = Abilities(device: "iPhone 17 Pro")
        abilities.register(.carPlay) { carPlay }
        let phone = MockDevice()
        given(phone).abilities.willReturn(abilities)
        given(phone).state.willReturn(.ready)
        given(phone).name.willReturn("iPhone 17 Pro")

        #expect(try phone.carPlayModels(in: models) == [homeView])
    }

    @Test func `should offer no models that show CarPlay when the car's screen is its own`() throws {
        let (models, _, _) = try Self.installed()
        let carPlay = MockCarPlay()
        given(carPlay).takes(.any).willReturn(false)
        var abilities = Abilities(device: "iPhone 18 Pro")
        abilities.register(.carPlay) { carPlay }
        let sim = MockDevice()
        given(sim).abilities.willReturn(abilities)
        given(sim).state.willReturn(.ready)
        given(sim).name.willReturn("iPhone 18 Pro")

        #expect(try sim.carPlayModels(in: models).isEmpty)
    }

    @Test func `should offer no models that show CarPlay when the device has no CarPlay`() throws {
        let (models, _, _) = try Self.installed()
        let watch = MockDevice()
        given(watch).abilities.willReturn(Abilities(device: "Apple Watch"))

        #expect(try watch.carPlayModels(in: models).isEmpty)
    }

    @Test func `should show the car's screen in a 3D render on a model that shows CarPlay`() throws {
        let (models, _, homeView) = try Self.installed()
        given(models).find(id: .value(DeviceModelID("homeview"))).willReturn(homeView)
        let carScreen = MockScreen()
        let display = MockDisplay()
        given(display).resolve().willReturn(DisplayBinding(
            kind: .carPlay, connectedScreenId: 0, portName: "car", size: Size(width: 3024, height: 1964)))
        given(display).screen().willReturn(carScreen)
        let carPlay = MockCarPlay()
        given(carPlay).screen.willReturn(try #require(homeView.definition.carScreen))
        given(carPlay).attach().willReturn(())
        given(carPlay).settle().willReturn(())
        given(carPlay).display.willReturn(display)
        var abilities = Abilities(device: "iPhone 17 Pro")
        abilities.register(.carPlay) { carPlay }
        let phone = MockDevice()
        given(phone).abilities.willReturn(abilities)
        given(phone).state.willReturn(.ready)
        given(phone).name.willReturn("iPhone 17 Pro")

        let shown = try phone.screen3D(choosing: DeviceModelID("homeview"), in: models)

        #expect(shown as AnyObject === carScreen)
    }

    @Test func `should show the device's own screen in a 3D render when no model is asked for`() throws {
        let models = MockDeviceModels()
        let own = MockScreen()
        var abilities = Abilities(device: "iPhone 17 Pro")
        abilities.register(.screen) { own }
        let phone = MockDevice()
        given(phone).abilities.willReturn(abilities)
        given(phone).name.willReturn("iPhone 17 Pro")
        given(phone).state.willReturn(.ready)

        #expect(try phone.screen3D(choosing: nil, in: models) as AnyObject === own)
        verify(models).match(deviceType: .any, deviceName: .any).called(0)
    }

    @Test func `should offer every installed model as the device's own except those that show CarPlay`() throws {
        let (models, iPhone, _) = try Self.installed()

        #expect(try MockDevice().modelChoices(in: models) == [iPhone])
    }

    private static func installed() throws -> (MockDeviceModels, InstalledDeviceModel, InstalledDeviceModel) {
        let iPhone = InstalledDeviceModel(
            definition: try DeviceModelDefinition.parsing(json: DeviceModelDefinitionTests.macBook),
            directoryURL: URL(fileURLWithPath: "/models/iphone"))
        let json = DeviceModelDefinitionTests.macBookJSON
            .replacingOccurrences(of: #""id": "macbook-pro-14-inch""#, with: #""id": "homeview""#)
            .replacingOccurrences(of: #""usesScreenOverlay": false"#,
                                  with: #""usesScreenOverlay": false, "carScreen": {"physicalWidthMm": 125, "safeInset": 44}"#)
        let homeView = InstalledDeviceModel(
            definition: try DeviceModelDefinition.parsing(json: Data(json.utf8)),
            directoryURL: URL(fileURLWithPath: "/models/homeview"))
        let models = MockDeviceModels()
        given(models).all().willReturn([iPhone, homeView])
        return (models, iPhone, homeView)
    }
}
