import BaguetteDevice
import Foundation

/// The CoreDevice family as a source of `Devices`: the real phones
/// `devicectl list devices` knows. Listing runs devicectl (~0.2 s), so the
/// last listing answers and a stale one is read again behind
/// (`RecentListing`). A host where devicectl can't list (no Xcode 15+) has
/// no phones.
final class CoreDevicePhones: Devices, @unchecked Sendable {
    typealias Refresh = RecentListing<PhysicalPhone>.Refresh

    private let devicectl: Devicectl
    private let coreDevice: CoreDeviceAccess
    private var listing: RecentListing<PhysicalPhone>!
    /// A phone streams its screen to one receiver, so its viewers share one.
    private let screens = SharedScreens()
    private let receivingCars = ReceivingCars()

    init(
        devicectl: Devicectl = Devicectl(),
        coreDevice: CoreDeviceAccess = .absent,
        clock: @escaping @Sendable () -> Date = Date.init,
        refresh: @escaping Refresh = { work in DispatchQueue.global(qos: .utility).async(execute: work) }
    ) {
        self.devicectl = devicectl
        self.coreDevice = coreDevice
        listing = RecentListing(clock: clock, refresh: refresh) { [devicectl] in Self.list(devicectl) }
    }

    var all: [any Device] {
        listing.items.map { CoreDevicePhone($0, devicectl: devicectl, screens: screens, coreDevice: coreDevice, receivingCars: receivingCars) }
    }

    func find(id: DeviceID) throws -> (any Device)? {
        all.first { $0.id == id }
    }

    /// nil when devicectl couldn't list.
    private static func list(_ devicectl: Devicectl) -> [PhysicalPhone]? {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("baguette-devicectl-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        guard (try? devicectl.runAndWait(["list", "devices", "--quiet", "--json-output", file.path])) != nil,
              let data = try? Data(contentsOf: file),
              let phones = try? PhysicalPhone.list(fromDevicectlJSON: data)
        else { return nil }
        return phones
    }
}

/// A real phone as a `Device`. The one place deciding what the CoreDevice
/// family can do: its screen live through CoreDevice (`CoreDeviceScreen`) —
/// or as stills through devicectl (`DevicectlScreen`) on a Mac without
/// CoreDevice — its pasteboard through devicectl, and touches through
/// CoreDevice's Universal HID service, and so its keys, typed as a keyboard's. Not orientation: devicectl's
/// `orientation set` exits 0 on a phone and leaves it as its sensors hold it.
/// Apps and location wait on verbs devicectl lacks (a push, a route).
struct CoreDevicePhone: Device {
    private let phone: PhysicalPhone
    private let devicectl: Devicectl
    private let screenRoute: PhoneScreenRoute
    private let screens: SharedScreens
    private let coreDevice: CoreDeviceAccess
    private let carPlayRoute: CarPlayRoute
    private let receivingCars: ReceivingCars
    /// How the phone reads the keys sent to it (`PhoneKeyboardLayout`).
    private let keyboardLayout: PhoneKeyboardLayout

    init(_ phone: PhysicalPhone, devicectl: Devicectl, screens: SharedScreens = SharedScreens(),
         screenRoute: PhoneScreenRoute = PhoneScreenRoute(environment: ProcessInfo.processInfo.environment),
         coreDevice: CoreDeviceAccess = .absent,
         carPlayRoute: CarPlayRoute = CarPlayRoute(environment: ProcessInfo.processInfo.environment),
         receivingCars: ReceivingCars = ReceivingCars(),
         keyboardLayout: PhoneKeyboardLayout = PhoneKeyboardLayout(environment: ProcessInfo.processInfo.environment)) {
        self.phone = phone
        self.devicectl = devicectl
        self.screens = screens
        self.screenRoute = screenRoute
        self.carPlayRoute = carPlayRoute
        self.receivingCars = receivingCars
        self.coreDevice = coreDevice
        self.keyboardLayout = keyboardLayout
    }

    var id: DeviceID { DeviceID(phone.udid) }
    var name: String { phone.name }
    var state: DeviceState { phone.state }
    var kind: DeviceKind {
        DeviceKind(platform: phone.platform, reality: .physical,
                   model: phone.marketingName, hardware: phone.productType,
                   os: phone.osVersion.map { "\(phone.platform.rawValue) \($0)" })
    }

    var abilities: Abilities {
        let (udid, devicectl, coreDevice) = (phone.udid, devicectl, coreDevice)
        var abilities = Abilities(device: phone.name)
        // One tunnel for every service reached through it.
        let tunnel = CoreDeviceTunnel(devicectl: devicectl, connect: coreDevice.connect)
        if let identifier = phone.coreDeviceIdentifier, coreDevice.isAvailable() {
            // Live through CoreDevice, turned into pictures by the receiver
            // `PhoneScreenRoute` picks; without CoreDevice, stills.
            // One live screen per phone, whoever watches it: a second stream
            // asked of the phone would take its picture from the first.
            let (route, screens, id) = (screenRoute, screens, self.id)
            abilities.register(.screen) {
                screens.view(of: id) {
                    CoreDeviceScreen(identifier: identifier, devicectl: devicectl, tunnel: tunnel,
                                     starter: coreDevice.mediaStream,
                                     makeReceiver: { try route.receiver() })
                }
            }
        } else {
            abilities.register(.screen) { DevicectlScreen(udid: udid, devicectl: devicectl) }
        }
        if let identifier = phone.coreDeviceIdentifier {
            // The touch service takes the phone's keys too: one capability.
            let digitizer = CoreDeviceDigitizer(identifier: identifier, hid: coreDevice.universalHID, tunnel: tunnel)
            abilities.register(.touch) { DigitizerTouch(digitizer: digitizer) }
            // keys only where this Xcode's UniversalHID can build their reports
            if coreDevice.universalHID.buildsKeyboardReports {
                abilities.register(.key) { PhoneKeys(keyboard: digitizer) }
                abilities.register(.typing) { LayoutTyping(key: PhoneKeys(keyboard: digitizer), layout: keyboardLayout) }
            }
            abilities.register(.hand, playedBy: .touch)
            // Its own accessibility service, over the tunnel.
            abilities.register(.accessibility) { RemoteAXAccessibility(identifier: identifier, tunnel: tunnel) }
        }
        abilities.register(.pasteboard) { DevicectlPasteboard(udid: udid, devicectl: devicectl) }
        // An iPhone's car is either its native receiver or Apple's CarPlay
        // Simulator, chosen within this family. An iPad doesn't do CarPlay.
        if phone.productType.hasPrefix("iPhone") {
            let cars = receivingCars, route = carPlayRoute, name = phone.name
            abilities.register(.carPlay) { cars.selection(phone: udid, name: name, route: route) }
        }
        return abilities
    }
}
