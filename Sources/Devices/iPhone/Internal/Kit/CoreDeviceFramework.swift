import BaguetteDevice
import Foundation

/// Xcode's private device stack (`CoreDevice.framework`), reached in-process
/// for what `devicectl` has no verb for — a phone's touchscreen and its live
/// screen. Weak-linked (see Package.swift): Swift binds CoreDevice's own
/// symbols with `@_silgen_name`, in `Internal/System/` (`CoreDeviceSymbols`,
/// `CoreDeviceManager`, `RemoteDevice`). What is decided about them — how
/// long to wait, what an answer means — is here and tested. The research is
/// docs/features/real-devices/design.md.
package enum CoreDeviceFramework {
    /// A value's size, from its type's value-witness table (one word before
    /// the metadata; the size is its ninth entry).
    package static func valueSize(_ metadata: UnsafeRawPointer) -> Int {
        let witnesses = metadata.load(fromByteOffset: -8, as: UnsafeRawPointer.self)
        return witnesses.load(fromByteOffset: 8 * 8, as: Int.self)
    }

    /// The symbols of `symbols` that `find` does not have: what this Mac's CoreDevice lacks of what a feature binds.
    package static func missing(_ symbols: [String], find: (String) -> UnsafeRawPointer?) -> [String] {
        symbols.filter { find($0) == nil }
    }

    /// `MediaStreamFunctions.init(device: RemoteDevice)`: how CoreDevice up to Xcode 27.2 builds the stream's functions. In
    /// CoreDevice 699 (Xcode 27.3) the init takes a `Device`, a class `RemoteDevice` doesn't inherit from.
    package static let mediaStreamFunctionsInit = "$s10CoreDevice20MediaStreamFunctionsV6deviceAcA06RemoteB0C_tcfC"
    /// `RemoteDevice.startMediaStream(with:) async throws`: there in CoreDevice 699, whose `MediaStreamFunctions` can't be
    /// built from a `RemoteDevice`.
    package static let remoteDeviceStartMediaStream =
        "$s10CoreDevice06RemoteB0C16startMediaStream4withAA0beF0V13StartResponseVAG0H7RequestV_tYaKFTu"

    /// How this Mac's CoreDevice starts a phone's stream. The way that is known to work is kept whenever it is there.
    package static func mediaStreamRoute(find: (String) -> UnsafeRawPointer?) -> MediaStreamRoute? {
        if find(mediaStreamFunctionsInit) != nil { return .functions }
        if find(remoteDeviceStartMediaStream) != nil { return .remoteDevice }
        return nil
    }

    /// What the stream lacks on this Mac's CoreDevice: the `prerequisites` that `find` does not have, and with no `route` the
    /// routing symbols too (without them the prerequisites alone can all be there and the list would say nothing).
    package static func missingForStream(_ prerequisites: [String], route: MediaStreamRoute?,
                                         find: (String) -> UnsafeRawPointer?) -> [String] {
        missing(prerequisites, find: find) + (route == nil ? [mediaStreamFunctionsInit, remoteDeviceStartMediaStream] : [])
    }

    /// The version of the CoreDevice framework Xcode installed on this Mac, when it can be read.
    package static var version: String? {
        Bundle(path: "/Library/Developer/PrivateFrameworks/CoreDevice.framework")?
            .infoDictionary?["CFBundleShortVersionString"] as? String
    }
}

/// Where the stream is started: on CoreDevice's `MediaStreamFunctions` built from a phone (its support-info query first),
/// or on the `RemoteDevice` itself.
package enum MediaStreamRoute: Equatable {
    case functions
    case remoteDevice
}

/// A capability CoreDevice can open on a device: the Swift type that
/// implements it and its `DeviceCapability` conformance, by symbol.
package struct CapabilityKind: Sendable {
    package let typeSymbol: String
    package let conformanceSymbol: String

    /// Universal HID: create, find and feed HID services on the device.
    package static let universalHID = CapabilityKind(
        typeSymbol: "$s10CoreDevice29UniversalHIDServiceCapabilityVN",
        conformanceSymbol: "$s10CoreDevice29UniversalHIDServiceCapabilityVAA0bE0AAWP")
}

/// What CoreDevice wrote for an opened capability: an existential of its
/// own implementation type, destroyed through that type's metadata.
package final class OpenedCapability: @unchecked Sendable {
    package let existential = UnsafeMutableRawPointer.allocate(
        byteCount: MemoryLayout<any OpaqueCapability>.size,
        alignment: MemoryLayout<any OpaqueCapability>.alignment)
    /// Set once CoreDevice has written the existential.
    package var isOpen = false

    package init() {}

    deinit {
        if isOpen {
            existential.assumingMemoryBound(to: (any OpaqueCapability).self).deinitialize(count: 1)
        }
        existential.deallocate()
    }
}

package enum CoreDeviceError: Error, CustomStringConvertible {
    case unavailable
    /// CoreDevice is here but lacks something a feature binds by symbol: another Xcode's CoreDevice, older or newer than the one
    /// Baguette was written against.
    case incompatible(feature: String, missing: [String], version: String?)
    /// CoreDevice didn't answer in time: a phone asleep, or a stalled tunnel.
    case noAnswer(String)

    package var description: String {
        switch self {
        case .unavailable: "CoreDevice is not available on this Mac"
        case let .incompatible(feature, missing, version):
            "this Mac's CoreDevice\(version.map { " (\($0))" } ?? "") cannot give \(feature)"
                + (missing.isEmpty ? "" : ": it lacks \(missing.joined(separator: ", "))")
        case let .noAnswer(what): "CoreDevice didn't answer \(what) in time"
        }
    }
}

/// Stands for any CoreDevice capability: gives Swift an existential's layout.
protocol OpaqueCapability {}
