import Foundation

/// Runtime bindings keep the optional USB library out of Baguette's load commands.
/// Library handles intentionally live for the process, like CoreDevice bindings.
final class MobileDeviceSymbols: @unchecked Sendable {
    typealias Handle = UnsafeMutableRawPointer
    typealias MakeDevice = @convention(c) (UnsafeMutablePointer<Handle?>, UnsafePointer<CChar>, Int32) -> Int32
    typealias Handshake = @convention(c) (Handle, UnsafeMutablePointer<Handle?>, UnsafePointer<CChar>) -> Int32
    typealias Start = @convention(c) (Handle, UnsafePointer<CChar>, UnsafeMutablePointer<Handle?>) -> Int32
    typealias Connect = @convention(c) (Handle, Handle, UnsafeMutablePointer<Handle?>) -> Int32
    typealias Free = @convention(c) (Handle) -> Int32
    typealias FreeDescriptor = @convention(c) (Handle) -> Int32
    typealias Send = @convention(c) (Handle, UnsafePointer<UInt8>, UInt32, UnsafeMutablePointer<UInt32>) -> Int32
    typealias Read = @convention(c) (Handle, UnsafeMutablePointer<UInt8>, UInt32, UnsafeMutablePointer<UInt32>, UInt32) -> Int32
    let makeDevice: MakeDevice
    let handshake: Handshake
    let start: Start
    let connect: Connect
    let freeDevice: Free
    let freeLockdown: Free
    let freeDescriptor: FreeDescriptor
    let freeConnection: Free
    let send: Send
    let read: Read

    init() throws {
        let paths = ["/opt/homebrew/lib/libimobiledevice-1.0.dylib", "/usr/local/lib/libimobiledevice-1.0.dylib"]
        guard let library = paths.compactMap({ dlopen($0, RTLD_NOW | RTLD_LOCAL) }).first else {
            throw CableError.libraryUnavailable
        }
        func load<T>(_ name: String, as type: T.Type) throws -> T {
            guard let address = dlsym(library, name) else { throw CableError.symbolUnavailable(name) }
            return unsafeBitCast(address, to: type)
        }
        makeDevice = try load("idevice_new_with_options", as: MakeDevice.self)
        handshake = try load("lockdownd_client_new_with_handshake", as: Handshake.self)
        start = try load("lockdownd_start_service", as: Start.self)
        connect = try load("service_client_new", as: Connect.self)
        freeDevice = try load("idevice_free", as: Free.self)
        freeLockdown = try load("lockdownd_client_free", as: Free.self)
        freeDescriptor = try load("lockdownd_service_descriptor_free", as: FreeDescriptor.self)
        freeConnection = try load("service_client_free", as: Free.self)
        send = try load("service_send", as: Send.self)
        read = try load("service_receive_with_timeout", as: Read.self)
    }
}

enum CableError: Error, LocalizedError {
    case libraryUnavailable, symbolUnavailable(String), operation(String, Int32)
    var errorDescription: String? {
        switch self {
        case .libraryUnavailable: "USB CarPlay requires libimobiledevice (brew install libimobiledevice)"
        case .symbolUnavailable(let name): "USB library does not expose \(name)"
        case .operation(let stage, let status): "USB CarPlay \(stage) failed (\(status)); unlock and trust the selected iPhone"
        }
    }
}
