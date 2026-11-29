import Foundation

struct CarDescription {
    enum Invalid: Error { case dimensions }
    static let displayID = "9D100001-BA6E-4000-8000-000000000001"
    static let touchID = "1001"
    let width: Int
    let height: Int
    let deviceID: String
    init(width: Int, height: Int, deviceID: String) throws {
        guard (1...65_535).contains(width), (1...65_535).contains(height) else { throw Invalid.dimensions }
        self.width = width; self.height = height; self.deviceID = deviceID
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
            "displays": [["uuid": Self.displayID, "type": 110, "widthPixels": width, "heightPixels": height,
                "widthPhysical": 200, "heightPhysical": max(1, 200 * height / width),
                "maxFPS": 30, "features": 10, "primaryInputDevice": 3]],
            "hidDevices": [["uuid": Self.touchID, "name": "Baguette Touchscreen", "hidProductID": 1,
                "hidVendorID": 2, "hidCountryCode": 0, "displayUUID": Self.displayID, "hidDescriptor": touchDescriptor]],
        ]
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
