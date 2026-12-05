import BaguetteDevice
import Foundation

struct CarDescription {
    enum Invalid: Error { case dimensions }
    static let displayID = "9D100001-BA6E-4000-8000-000000000001"
    static let touchID = "1001"
    let screen: CarScreen
    let deviceID: String
    var width: Int { screen.width }
    var height: Int { screen.height }
    init(screen: CarScreen, deviceID: String) throws {
        guard screen.isDescribable else { throw Invalid.dimensions }
        self.screen = screen; self.deviceID = deviceID
    }
    init(width: Int, height: Int, deviceID: String) throws {
        try self.init(screen: CarScreen(width: width, height: height, physicalWidthMm: 200), deviceID: deviceID)
    }
    var info: [String: Any] {
        let resources: [[String: Any]] = [1, 2].map {
            ["resourceID": $0, "transferType": 1, "transferPriority": 100,
             "takeConstraint": 100, "borrowConstraint": 100, "unborrowConstraint": 100]
        }
        return [
            "name": "Baguette", "model": "Car", "manufacturer": "tddworks", "sourceVersion": "950.7.1",
            "features": Int(0x615653aee2) & ~Int(0x10004540a00), "statusFlags": 4,
            "deviceID": deviceID, "bluetoothIDs": [String](), "rightHandDrive": false,
            "keepAliveLowPower": false, "keepAliveSendStatsAsBody": false,
            "modes": ["resources": resources, "appStates": [
                ["appStateID": 2, "state": false], ["appStateID": 1, "speechMode": -1.0], ["appStateID": 3, "state": false],
            ]],
            "displays": [display],
            "hidDevices": [["uuid": Self.touchID, "name": "Baguette Touchscreen", "hidProductID": 1,
                "hidVendorID": 2, "hidCountryCode": 0, "displayUUID": Self.displayID, "hidDescriptor": touchDescriptor]],
        ]
    }
    /// The car's one screen. A safe inset becomes a full-screen view area
    /// whose safe area is inset on every side; CarPlay keeps its controls
    /// inside it and draws its wallpaper to the edges.
    private var display: [String: Any] {
        let physical = screen.physicalWidthMm
        var display: [String: Any] = [
            "uuid": Self.displayID, "type": 110, "widthPixels": width, "heightPixels": height,
            "widthPhysical": physical, "heightPhysical": max(1, physical * height / width),
            "maxFPS": 30, "features": 10, "primaryInputDevice": 3,
        ]
        let inset = screen.safeInset
        guard inset > 0 else { return display }
        display["viewAreas"] = [[
            "widthPixels": width, "heightPixels": height, "originXPixels": 0, "originYPixels": 0,
            "safeArea": [
                "widthPixels": width - 2 * inset, "heightPixels": height - 2 * inset,
                "originXPixels": inset, "originYPixels": inset, "drawUIOutsideSafeArea": true,
            ] as [String: Any],
        ] as [String: Any]]
        display["initialViewArea"] = 0
        return display
    }
    var touchDescriptor: Data {
        var bytes: [UInt8] = [0x05, 0x0d, 0x09, 0x04, 0xa1, 0x01]
        for _ in 0..<2 {
            bytes += [0x05, 0x0d, 0x09, 0x22, 0xa1, 0x02,
                0x09, 0x38, 0x75, 0x08, 0x95, 0x01, 0x81, 0x02,
                0x15, 0, 0x25, 1, 0x09, 0x33, 0x75, 1, 0x95, 1, 0x81, 2, 0x95, 7, 0x81, 3,
                0x05, 1, 0x26, UInt8(width & 255), UInt8(width >> 8), 0x09, 0x30, 0x75, 16, 0x95, 1, 0x81, 2,
                0x26, UInt8(height & 255), UInt8(height >> 8), 0x09, 0x31, 0x81, 2, 0xc0]
        }
        bytes.append(0xc0); return Data(bytes)
    }
    func touch(_ contact: Contact, touching: Bool) -> Data {
        let x = Int((min(1, max(0, contact.x)) * Double(width)).rounded())
        let y = Int((min(1, max(0, contact.y)) * Double(height)).rounded())
        return Data([0, touching ? 1 : 0, UInt8(x & 255), UInt8(x >> 8), UInt8(y & 255), UInt8(y >> 8), 1, 0, 0, 0, 0, 0])
    }
}
