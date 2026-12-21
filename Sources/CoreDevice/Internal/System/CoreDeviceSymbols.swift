import BaguetteDeviceFamilies
import Foundation

/// CoreDevice's symbols, looked up in this process. Weak-linked symbols
/// are null on a Mac without CoreDevice, so nothing is called before
/// `isAvailable` says yes.
extension CoreDeviceFramework {
    /// Whether this Mac has CoreDevice.
    static var isAvailable: Bool {
        return symbol("$s10CoreDevice0B7ManagerC6sharedACvgZ") != nil
    }

    /// The phone CoreDevice knows by `identifier` (its CoreDevice identifier,
    /// not the UDID), or nil when it isn't listed or CoreDevice is absent.
    static func device(_ identifier: UUID) -> RemoteDevice? {
        guard isAvailable else { return nil }
        return DeviceManager.shared?.device(identifier)
    }

    /// A type by its metadata accessor (`…Ma`), for CoreDevice's resilient types.
    static func type(_ accessor: String) -> Any.Type? {
        typealias Accessor = @convention(thin) (Int) -> (UnsafeRawPointer, Int)
        guard let pointer = symbol(accessor) else { return nil }
        return unsafeBitCast(unsafeBitCast(pointer, to: Accessor.self)(0).0, to: Any.Type.self)
    }

    /// Whether CoreDevice's `RemoteDevice` is a subclass of its `Device` (CoreDevice 699 has both).
    static func remoteDeviceIsDevice() -> Bool {
        guard let remote = type("$s10CoreDevice06RemoteB0CMa") as? AnyClass,
              let device = type("$s10CoreDevice0B0CMa") as? AnyClass else { return false }
        var current: AnyClass? = remote
        while let candidate = current {
            if ObjectIdentifier(candidate) == ObjectIdentifier(device) { return true }
            current = class_getSuperclass(candidate)
        }
        return false
    }

    /// A CoreDevice or UniversalHID symbol (type metadata, a conformance).
    static func symbol(_ mangledName: String) -> UnsafeRawPointer? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), mangledName).map(UnsafeRawPointer.init)
    }
}
