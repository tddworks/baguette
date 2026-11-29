import Foundation

/// The Bonjour identity and the iAP2 invitation describe the same car.
struct CarAdvertisement {
    let deviceID: String
    let pairingID: String
    let publicKey: Data
    var entries: [String: String] {
        ["deviceid": deviceID, "features": "0x44540380,0x61", "flags": "0x4",
         "model": "Baguette", "srcvers": "950.7.1", "protovers": "1.1",
         "pi": pairingID, "pk": publicKey.map { String(format: "%02x", $0) }.joined()]
    }
}
