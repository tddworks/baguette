import Foundation

/// One-shot OS snapshots. Selection of the phone/NCM descendants is pure.
enum HostCarUSBNetwork {
    static func snapshot() throws -> [[String: Any]] {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/ioreg")
        process.arguments = ["-a", "-r", "-n", "iPhone", "-l"]
        process.standardOutput = pipe; process.standardError = FileHandle.nullDevice
        try process.run()
        let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return try PropertyListSerialization.propertyList(from: bytes, format: nil) as? [[String: Any]] ?? []
    }
    static func mac(interface: String) -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0 else { return nil }
        defer { freeifaddrs(head) }
        var current = head
        while let entry = current {
            defer { current = entry.pointee.ifa_next }
            guard String(cString: entry.pointee.ifa_name) == interface,
                  let address = entry.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK) else { continue }
            let link = UnsafeRawPointer(address).assumingMemoryBound(to: sockaddr_dl.self).pointee
            guard link.sdl_alen == 6, Int(address.pointee.sa_len) >= 8 + Int(link.sdl_nlen) + 6 else { continue }
            let start = UnsafeRawPointer(address).advanced(by: 8 + Int(link.sdl_nlen)).assumingMemoryBound(to: UInt8.self)
            return (0..<6).map { String(format: "%02X", start[$0]) }.joined(separator: ":")
        }
        return nil
    }
    static func ipv4(interface: String) -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0 else { return nil }
        defer { freeifaddrs(head) }
        var current = head
        while let entry = current {
            defer { current = entry.pointee.ifa_next }
            guard String(cString: entry.pointee.ifa_name) == interface,
                  let address = entry.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                return String(cString: host)
            }
        }
        return nil
    }
}
