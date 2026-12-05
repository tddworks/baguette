import BaguetteDevice
import BaguetteDeviceFamilies
import Foundation
import HTTPTypes
import Hummingbird
import HummingbirdWebSocket
import NIOCore

/// The companion-screens route — what the focus-mode rail asks before
/// it offers anything. Kept out of `Server.swift`'s main body for the
/// same reason the interface and plugin routes are: that file's
/// router-builder inference grinds once too many closures share one
/// function.
extension Server {

    /// `GET /devices/:udid/companion-screens.json`
    ///
    /// Browser-facing only. It reports what the host has attached to a
    /// device, which is the sort of thing a plugin should have to
    /// declare a capability for, and no capability covers it yet — so
    /// it rides the browser-trust check alone.
    func registerCompanionScreenRoutes(
        on router: Router<BasicWebSocketRequestContext>,
        rejectUntrustedBrowser: @escaping @Sendable (Request) -> Response?
    ) {
        let devices = allDevices
        let models = self.models
        for path in Self.deviceRoutes("carplay-receiver") {
            router.get(RouterPath(path)) { r, _ in
                if let rejected = rejectUntrustedBrowser(r) { return rejected }
                return Self.carPlayReceiver(udid: Self.udidParam(r), body: nil, devices: devices, models: models)
            }
            router.post(RouterPath(path)) { r, _ in
                if let rejected = rejectUntrustedBrowser(r) { return rejected }
                let buffer = try? await r.body.collect(upTo: 64 * 1024)
                return Self.carPlayReceiver(udid: Self.udidParam(r), body: buffer.map { String(buffer: $0) } ?? "", devices: devices, models: models)
            }
        }

        for path in Self.deviceRoutes("companion-screens.json") {
            router.get(RouterPath(path)) { r, _ in
                if let rejected = rejectUntrustedBrowser(r) { return rejected }
                switch Self.readCompanionScreens(udid: Self.udidParam(r), devices: devices) {
                case .ok(let json):
                    return Self.jsonResponse(json)
                case .unknownDevice:
                    return Self.pluginError("unknown udid: \(Self.udidParam(r))", status: .notFound)
                case .refused(let refusal):
                    return Self.refusal(refusal)
                }
            }
        }

        // Reaches into the guest (and, on an older CoreSimulator, drives
        // Simulator.app's menus), so it stays browser-only and out of reach
        // of plugins — not a capability to hand out with a manifest line.
        // Three segments, not `…/companion-screens/carplay`: `udidParam`
        // reads the udid positionally as the second-to-last one.
        for path in Self.deviceRoutes("carplay-display") {
            router.post(RouterPath(path)) { r, _ in
                if let rejected = rejectUntrustedBrowser(r) { return rejected }
                switch Self.reattachCarPlay(udid: Self.udidParam(r), devices: devices) {
                case .ok(let json):
                    return Self.jsonResponse(json)
                case .unknownDevice:
                    return Self.pluginError("unknown udid: \(Self.udidParam(r))", status: .notFound)
                case .refused(let refusal):
                    return Self.refusal(refusal)
                case .failed(let message):
                    return Self.pluginError(
                        "could not attach CarPlay: \(message)", status: .internalServerError)
                }
            }
        }
    }

    static func carPlayReceiver(udid: String, body: String?, devices: any Devices, models: any DeviceModels) -> Response {
        let car: any CarPlay
        switch role(.carPlay, of: udid, in: devices) {
        case .unknownDevice: return pluginError("unknown udid: " + udid, status: .notFound)
        case .refused(let error): return refusal(error)
        case .role(let value): car = value
        }
        // The body may choose the receiver, the car's screen, or both. A
        // screen is named by the model that supplies it (`null`: standard).
        let device: any Device
        do { device = try devices.device(DeviceID(udid)) }
        catch { return pluginError("unknown udid: " + udid, status: .notFound) }
        let supplied = (try? device.carPlayModels(in: models)) ?? []
        do {
            if let body {
                guard let fields = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any] else {
                    return pluginError("Choose a valid CarPlay receiver", status: .badRequest)
                }
                if let raw = fields["receiver"] {
                    guard let name = raw as? String, let receiver = CarPlayReceiver(rawValue: name) else {
                        return pluginError("Choose a valid CarPlay receiver", status: .badRequest)
                    }
                    guard car.receivers.contains(receiver) else { throw CarPlayChoiceError.unsupported }
                    try car.choose(receiver, identityDirectory: fields["identityDirectory"] as? String)
                }
                if let raw = fields["screen"] {
                    let screen: CarScreen
                    if raw is NSNull {
                        screen = .standard
                    } else if let id = raw as? String,
                              let model = supplied.first(where: { $0.definition.id.rawValue == id }),
                              let carScreen = model.definition.carScreen {
                        screen = carScreen
                    } else {
                        return pluginError("No installed model supplies that CarPlay screen", status: .badRequest)
                    }
                    try car.choose(screen: screen)
                }
            }
            // Which model's screen the car has, if any; nil is the standard one.
            let current = supplied.first { $0.definition.carScreen == car.screen }
            let state: [String: Any] = [
                "receiver": car.receiver?.rawValue ?? NSNull(),
                "receivers": car.receivers.map(\.rawValue),
                "identityDirectory": car.identityDirectory ?? NSNull(),
                "screen": current.map { $0.definition.id.rawValue } ?? NSNull(),
                "screens": supplied.map { ["id": $0.definition.id.rawValue, "displayName": $0.definition.displayName] },
            ]
            let data = try JSONSerialization.data(withJSONObject: state, options: [.sortedKeys])
            return jsonResponse(String(decoding: data, as: UTF8.self))
        } catch { return pluginError(error.localizedDescription, status: .badRequest) }
    }

    enum CompanionScreensOutcome: Equatable {
        case ok(String)
        case unknownDevice
        case refused(DeviceError)
    }

    enum CarPlayReattachOutcome: Equatable {
        /// The resulting availability, in the same shape the rail reads.
        case ok(String)
        case unknownDevice
        case refused(DeviceError)
        case failed(String)
    }

    /// Attach (or reattach) this device's CarPlay display, then say what
    /// it can do afterwards.
    ///
    /// Attaching can succeed and still leave nothing to stream, so the
    /// answer is a fresh bind probe rather than `{"ok":true}`.
    static func reattachCarPlay(
        udid: String, devices: any Devices
    ) -> CarPlayReattachOutcome {
        let carPlay: any CarPlay
        switch role(.carPlay, of: udid, in: devices) {
        case .unknownDevice: return .unknownDevice
        case .refused(let refusal): return .refused(refusal)
        case .role(let role): carPlay = role
        }
        do {
            try carPlay.reattach()
        } catch {
            return .failed(error.localizedDescription)
        }
        switch readCompanionScreens(udid: udid, devices: devices) {
        case .ok(let json):   return .ok(json)
        case .unknownDevice:  return .unknownDevice
        case .refused(let refusal): return .refused(refusal)
        }
    }

    /// What extra screens this device can show right now.
    ///
    /// CarPlay availability is a **bind**, not a name lookup.
    /// `CarPlay.isAttached` answers the easier question
    /// — does Connected Screens list something of that type — and a
    /// device can carry a registered CarPlay screen with no framebuffer
    /// behind it, left over from an enable whose host window has gone.
    /// The host is quite clear about it (`simctl screenshot` on that
    /// screen fails with "Timeout waiting for screen surfaces"), but the
    /// name is still in the list. Believing the name lights the rail and
    /// opens a pane that can never paint.
    ///
    /// So we ask the same `resolve()` the stream asks. If it can't bind,
    /// the stream couldn't either, and the useful answer is the
    /// instructions for attaching a working one.
    ///
    /// Only an unknown udid fails. Both probes answer "no" rather than
    /// throwing — a shutdown device resolves nothing, and an unreadable
    /// pairing table yields no watch — so a device that is merely off
    /// still gets a renderable answer instead of a 500 the rail would
    /// have to guess at.
    static func readCompanionScreens(
        udid: String, devices: any Devices
    ) -> CompanionScreensOutcome {
        guard !udid.isEmpty, let device = (try? devices.find(id: DeviceID(udid))) ?? nil else {
            return .unknownDevice
        }
        // The device's own abilities, not `require`: a device that is merely
        // off still answers (it resolves no CarPlay screen), as the rail
        // needs. Each screen is its own ability — a phone on a cable has
        // CarPlay but pairs no watch through baguette — so only a device
        // with neither is refused, by the CarPlay name.
        let carPlay = try? device.abilities.require(.carPlay)
        let pairing = try? device.abilities.require(.watchPairing)
        if carPlay == nil, pairing == nil {
            do { _ = try device.abilities.require(.carPlay) } catch let refusal as DeviceError {
                return .refused(refusal)
            } catch {}
            return .unknownDevice
        }
        // The binding's own size, so the rail names what it bound.
        let screens = CompanionScreens(
            externalSize: (try? carPlay?.display.resolve())?.size,
            watch: pairing?.watch
        )
        return .ok(screens.json)
    }
}
