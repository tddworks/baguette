import Foundation

/// libimobiledevice performs usbmuxd, lockdown and TLS. Only bare boundary
/// calls live here; link framing, retries and authentication live beside it.
final class HostAccessoryBytes: AccessoryBytes, @unchecked Sendable {
    private let api: MobileDeviceSymbols
    private var connection: UnsafeMutableRawPointer?
    init() throws { api = try MobileDeviceSymbols() }
    deinit { close() }

    func open(phone: String) throws {
        close()
        var device: UnsafeMutableRawPointer?
        try check(api.makeDevice(&device, phone, 2), "find selected phone")
        guard let device else { throw CableError.operation("find selected phone", -1) }
        defer { _ = api.freeDevice(device) }
        var client: UnsafeMutableRawPointer?
        try check(api.handshake(device, &client, "Baguette"), "trust handshake")
        guard let client else { throw CableError.operation("trust handshake", -1) }
        defer { _ = api.freeLockdown(client) }
        var descriptor: UnsafeMutableRawPointer?
        try check(api.start(client, "com.apple.carkit.service", &descriptor), "start carkit")
        guard let descriptor else { throw CableError.operation("start carkit", -1) }
        defer { _ = api.freeDescriptor(descriptor) }
        try check(api.connect(device, descriptor, &connection), "connect carkit TLS")
    }

    func receive(timeout: UInt32) throws -> Data? {
        guard let connection else { throw CableError.operation("read closed connection", -1) }
        var buffer = [UInt8](repeating: 0, count: 65_535)
        var count: UInt32 = 0
        let status = api.read(connection, &buffer, UInt32(buffer.count), &count, timeout)
        if count > 0 { return Data(buffer.prefix(Int(count))) }
        if status == -7 { return nil }
        try check(status, "read carkit")
        return Data()
    }

    func send(_ bytes: Data) throws {
        guard let connection else { throw CableError.operation("write closed connection", -1) }
        try bytes.withUnsafeBytes { raw in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            var offset = 0
            while offset < bytes.count {
                var count: UInt32 = 0
                try check(api.send(connection, base.advanced(by: offset), UInt32(bytes.count - offset), &count), "write carkit")
                guard count > 0 else { throw CableError.operation("write closed connection", -1) }
                offset += Int(count)
            }
        }
    }

    func close() {
        if let connection { _ = api.freeConnection(connection) }
        connection = nil
    }

    private func check(_ status: Int32, _ stage: String) throws {
        guard status == 0 else { throw CableError.operation(stage, status) }
    }
}
