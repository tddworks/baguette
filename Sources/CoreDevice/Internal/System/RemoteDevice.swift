import BaguetteDeviceFamilies
import Foundation


/// A device as CoreDevice lists it.
struct RemoteDevice: @unchecked Sendable {
    let object: RemoteDeviceObject

    var identifier: UUID { object.identifier() }

    /// Bring this device's tunnel up, and keep it. Blocks until CoreDevice answers.
    func connect() throws {
        let object = self.object
        try CoreDeviceAnswer.wait(upTo: 15, for: "connecting") { try await object.connect() }
    }

    /// Open `kind` on this device. Blocks until CoreDevice answers.
    func open(_ kind: CapabilityKind) throws -> OpenedCapability {
        guard let type = CoreDeviceFramework.symbol(kind.typeSymbol),
              let conformance = CoreDeviceFramework.symbol(kind.conformanceSymbol)
        else {
            throw CoreDeviceError.incompatible(
                feature: "touch and keys (Universal HID)",
                missing: CoreDeviceFramework.missing([kind.typeSymbol, kind.conformanceSymbol], find: CoreDeviceFramework.symbol),
                version: CoreDeviceFramework.version)
        }
        let capability = OpenedCapability()
        let (object, symbols) = (self.object, Symbols(type: type, conformance: conformance))
        return try CoreDeviceAnswer.wait(upTo: 15, for: "opening \(kind.typeSymbol)") {
            // CapabilityStaticMember<T> holds nothing, but is resilient: the
            // call takes its address, T's metadata and T's conformance.
            let member = UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1)
            defer { member.deallocate() }
            try await object.implementation(capability.existential, member, symbols.type, symbols.conformance)
            capability.isOpen = true
            return capability
        }
    }

    /// Start the device's live screen stream (`MediaStreamFunctions.startMediaStream(with:)`, or `startMediaStream(with:)` of
    /// the device itself in CoreDevice 699), its request made by `makeRequest` once the tunnel is up; the answer is the
    /// `StartResponse`'s JSON (see `MediaStreamHandshake`). Blocks until CoreDevice answers.
    func startMediaStream(_ makeRequest: @escaping @Sendable () throws -> [String: Any]) throws -> [String: Any] {
        let route = CoreDeviceFramework.mediaStreamRoute(find: CoreDeviceFramework.symbol)
        let missing = CoreDeviceFramework.missingForStream(Self.mediaStreamSymbols(for: route ?? .functions), route: route,
                                                           find: CoreDeviceFramework.symbol)
        guard missing.isEmpty, let route else {
            throw CoreDeviceError.incompatible(feature: "the live stream", missing: missing, version: CoreDeviceFramework.version)
        }
        guard let requestType = CoreDeviceFramework.type("$s10CoreDevice0B11MediaStreamV12StartRequestVMa") as? Decodable.Type,
              let responseType = CoreDeviceFramework.type("$s10CoreDevice0B11MediaStreamV13StartResponseVMa")
        else { throw CoreDeviceError.unavailable }
        var supportType: Any.Type = Void.self
        if route == .functions {
            guard let type = CoreDeviceFramework.type("$s10CoreDevice0B11MediaStreamV19SupportInfoResponseVMa"),
                  let functions = CoreDeviceFramework.symbol("$s10CoreDevice20MediaStreamFunctionsVN"),
                  CoreDeviceFramework.valueSize(functions) <= MemoryLayout<MediaStreamFunctionsWords>.size
            else { throw CoreDeviceError.unavailable }
            supportType = type
        }
        let handshake = MediaStreamHandshake(requestType: requestType, responseType: responseType, supportType: supportType)
        let call = MediaStreamCall(object: object, route: route, handshake: handshake, makeRequest: makeRequest)
        guard let json = try CoreDeviceAnswer.wait(upTo: 20, for: "starting the stream", { try await call.run() })
        else { throw CoreDeviceError.unavailable }
        return json
    }

    /// What `startMediaStream` binds on `route`: the types' metadata accessors and the entry points. The route itself is
    /// chosen apart (`CoreDeviceFramework.mediaStreamRoute`), the `MediaStreamFunctions` init being the one that moved.
    static func mediaStreamSymbols(for route: MediaStreamRoute) -> [String] {
        let types = [
            "$s10CoreDevice0B11MediaStreamV12StartRequestVMa",
            "$s10CoreDevice0B11MediaStreamV13StartResponseVMa",
        ]
        switch route {
        case .remoteDevice: return types
        case .functions:
            return types + [
                "$s10CoreDevice0B11MediaStreamV19SupportInfoResponseVMa",
                "$s10CoreDevice20MediaStreamFunctionsVN",
                "$s10CoreDevice20MediaStreamFunctionsV05mediaD11SupportInfoAA0bcD0V0gH8ResponseVvgTu",
                "$s10CoreDevice20MediaStreamFunctionsV05startcD04withAA0bcD0V13StartResponseVAG0H7RequestV_tYaKFTu",
            ]
        }
    }

    private struct Symbols: @unchecked Sendable {
        let type: UnsafeRawPointer
        let conformance: UnsafeRawPointer
    }
}

