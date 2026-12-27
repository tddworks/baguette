import BaguetteDevice
import Foundation
import ObjectiveC

/// Production `Simulator` — owns identity + state plus the verbs that
/// touch the booted iOS guest. Resolves a fresh `SimDevice` via
/// `host.resolveDevice(udid:)` on each operation so we never act on a
/// stale `NSObject` (CoreSimulator returns a new one when state
/// changes; clients that cached the first ref get hit with `EBADF`-ish
/// errors on subsequent calls).
///
/// Constructed by `CoreSimulators.all` — this type is the only place
/// in the codebase that knows about CoreSimulator's `bootWithError:` /
/// `shutdownWithError:` selectors, and the only place that hands raw
/// UDIDs to `SimulatorKitScreen` / `IndigoHIDInput` /
/// `AXPTranslatorAccessibility` / `SimDeviceLogStream` /
/// `PurpleEventOrientation`.
final class CoreSimulator: Simulator, @unchecked Sendable {
    let udid: String
    let name: String
    let state: SimulatorState
    let runtime: String
    let deviceTypeName: String
    let metadata: SimulatorMetadata
    let deviceSetPath: String?

    private let host: any DeviceHost
    /// Where each program it runs in the guest is: the hinge reads with
    /// `CoreMotionAngle` and folds with `DeviceHubControls`, a foldable's keys
    /// go through `HIDButtons`, accessibility asks `AXPFrontmost` for the
    /// frontmost app.
    let programs: InjectedProgramPaths

    init(
        udid: String,
        name: String,
        state: SimulatorState,
        runtime: String,
        deviceTypeName: String,
        host: any DeviceHost,
        deviceSetPath: String? = nil,
        programs: InjectedProgramPaths = .bundled,
        metadata: SimulatorMetadata = SimulatorMetadata()
    ) {
        self.programs = programs
        self.udid = udid
        self.name = name
        self.state = state
        self.runtime = runtime
        self.deviceTypeName = deviceTypeName
        self.metadata = metadata
        self.host = host
        self.deviceSetPath = deviceSetPath
    }

    func boot() throws {
        guard let device = host.resolveDevice(udid: udid) else {
            throw SimulatorError.notFound(udid: udid)
        }

        // Try bootWithOptions:error: first (headless boot, persists past disconnect).
        let bootOpts = NSSelectorFromString("bootWithOptions:error:")
        if device.responds(to: bootOpts) {
            var err: NSError?
            let opts: NSDictionary = ["persist": true]
            if invokeBoolWithObjAndError(device, bootOpts, opts, &err) { return }
            if let err { logErr("bootWithOptions failed: \(err)") }
        }

        let bootSel = NSSelectorFromString("bootWithError:")
        if device.responds(to: bootSel) {
            var err: NSError?
            if invokeBoolWithError(device, bootSel, &err) { return }
            if let err { logErr("bootWithError failed: \(err)") }
        }

        throw SimulatorError.bootFailed
    }

    func shutdown() throws {
        guard let device = host.resolveDevice(udid: udid) else {
            throw SimulatorError.notFound(udid: udid)
        }
        let sel = NSSelectorFromString("shutdownWithError:")
        guard device.responds(to: sel) else { throw SimulatorError.shutdownFailed }
        var err: NSError?
        guard invokeBoolWithError(device, sel, &err) else {
            if let err { logErr("shutdownWithError failed: \(err)") }
            throw SimulatorError.shutdownFailed
        }
    }

    /// The device's own plane, bound before use.
    ///
    /// These used to open an unbound `SimulatorKitScreen` (largest
    /// surface each tick) and an `IndigoHIDInput` on the built-in slot.
    /// Both are right on a single-panel device and both are wrong on a
    /// foldable: iPhone Duo's largest surface and its built-in slot are
    /// the unfolded panel, dark while folded. Going through the phone
    /// `Display` binds the panel Connected Screens names `primary` for
    /// the framebuffer, and — only when there are several panels —
    /// addresses that panel's own digitizer. See `SimulatorKitDisplay`.
    func screen() -> any Screen {
        displays().phone.screen()
    }

    func input() -> any HID {
        displays().phone.input()
    }

    func appleTVInput() -> AppleTVInput {
        AppleTVInput(over: IndigoConnection(udid: udid, host: host))
    }

    func visionProInput() -> VisionProInput {
        let connection = IndigoConnection(udid: udid, host: host)
        let key = "\(deviceSetPath ?? "")/\(udid)"
        let viewpoint = HeadsetViewpoint.forDevice(key, over: connection)
        return VisionProInput(
            over: connection, viewpoint: viewpoint,
            hands: HeadsetHands.forDevice(key, over: connection, viewpoint: viewpoint))
    }

    func displays() -> any Displays {
        let platform = DeviceKind.Platform(runtime: runtime)
        return SimulatorKitDisplays(
            udid: udid, host: host, hinge: hinge(),
            keys: HIDButtonsKeys.forDevice(udid, deviceSetPath: deviceSetPath, path: programs.hidButtons),
            body: ButtonUsage.onBody(of: platform),
            wheel: SimulatorWheel.works(on: runtime),
            rotates: platform != .tvOS,
            angleReader: CoreMotionHinge(udid: udid, deviceSetPath: deviceSetPath, path: programs.coreMotionAngle),
            deviceSetPath: deviceSetPath)
    }

    /// One monitor per device: sockets share a watch and binds read the
    /// last sample while it runs. See `SharedHinge`.
    func hinge() -> any Hinge {
        SharedHinge.forDevice(
            udid, deviceSetPath: deviceSetPath,
            make: { [programs] in CoreMotionHinge(udid: udid, deviceSetPath: deviceSetPath, path: programs.coreMotionAngle) },
            motor: DeviceHubControls.forDevice(udid, deviceSetPath: deviceSetPath, path: programs.deviceHubControls),
            presenting: { [udid] in CoreDeviceDisplays.presentingPanel(udid: udid) })
    }

    func carPlay() -> any CarPlay {
        let (udid, deviceSetPath) = (self.udid, self.deviceSetPath)
        let display = SimulatorKitDisplay(
            kind: .carPlay, udid: udid, deviceSetPath: deviceSetPath, host: host,
            enumerateIO: { try SimctlCapture.enumerate(udid: udid, deviceSetPath: deviceSetPath) },
            hinge: hinge(), wheel: SimulatorWheel.works(on: runtime))
        return SimulatorCarPlay.of(self, host: host, deviceSetPath: deviceSetPath, display: display)
    }

    func accessibility() -> any Accessibility {
        // The observed phone panel supplies the point space, orientation
        // and identity every AX result is expressed in.
        let display = displays().phone
        let frontmost = programs.axpFrontmost
        let runtime = self.runtime
        return AXPTranslatorAccessibility(
            udid: udid, host: host, deviceSetPath: deviceSetPath,
            frontmostPID: { try AXPTranslatorFrontmost.pid(udid: $0, deviceSetPath: $1, runtime: runtime, path: frontmost) },
            recheckGeometry: { try display.recheckedScreen() },
            displayGeometry: { try display.observedScreen() }
        )
    }

    func logs() -> any LogStream {
        SimDeviceLogStream(udid: udid, host: host, deviceSetPath: deviceSetPath)
    }

    func orientation() -> any Orientation {
        SimulatorOrientation(
            isFoldable: { [udid, host] in
                let ports = try SimulatorKitFramebuffers.sizedFramebuffers(udid: udid, host: host)
                return IntegratedPanels.several(in: ports)
            },
            motor: DeviceHubControls.forDevice(udid, deviceSetPath: deviceSetPath, path: programs.deviceHubControls),
            standard: PurpleEventOrientation(udid: udid, host: host)
        )
    }

    func statusBar() -> any StatusBar {
        SimctlStatusBar(udid: udid, deviceSetPath: deviceSetPath)
    }

    func interface() -> any Interface {
        SimctlInterface(udid: udid, deviceSetPath: deviceSetPath)
    }

    func privacy() -> any Privacy {
        SimctlPrivacy(udid: udid, deviceSetPath: deviceSetPath)
    }

    func location() -> any Location {
        SimctlLocation(udid: udid, deviceSetPath: deviceSetPath)
    }

    func shake() -> any Shake {
        SimctlShake(udid: udid, deviceSetPath: deviceSetPath)
    }

    /// Resolves the bundled `VirtualMotion.dylib` on the way through, since
    /// publishing an intent is useless without the dylib that reads it. A
    /// build that doesn't ship the dylib yields a handle whose `publish`
    /// throws `MotionError.dylibMissing` rather than silently doing nothing.
    func camera() -> any Camera {
        SimulatorCamera(simulator: self, injection: SimctlSimulatorInjection())
    }

    func motion() -> any Motion {
        SharedFileMotion(
            fileURL: URL(fileURLWithPath: SharedFileMotion.path(forUDID: udid)),
            dylibPath: InjectedDylibInstaller.installIfNeeded(.motion),
            injection: SimctlSimulatorInjection(),
            simulator: self
        )
    }

    /// Resolves the bundled `VirtualNetwork.dylib` on the way through, since
    /// publishing a condition is useless without the dylib that applies it.
    /// A build that doesn't ship the dylib yields a handle whose `apply`
    /// throws `NetworkError.dylibMissing` rather than silently doing nothing
    /// — which for a throttle would be indistinguishable from working.
    func network() -> any Network {
        SharedFileNetwork(
            fileURL: URL(fileURLWithPath: SharedFileNetwork.path(forUDID: udid)),
            dylibPath: InjectedDylibInstaller.installIfNeeded(.network),
            injection: SimctlSimulatorInjection(),
            simulator: self
        )
    }

    /// The input surface Device Hub can take over, and its repair.
    func inputSurface() -> any InputSurface {
        SimctlInputSurface(simulator: self)
    }

    func pasteboard() -> any Pasteboard {
        SimctlPasteboard(udid: udid, deviceSetPath: deviceSetPath)
    }

    /// Every app baguette launches loads `DefaultsLookups.dylib` on top of
    /// what the device has armed, so it can say which preferences it looks
    /// up. A build without the dylib launches plainly.
    func notify() -> any Notify {
        SimctlApps(udid: udid, deviceSetPath: deviceSetPath)
    }

    func apps() -> any Apps {
        SimctlApps(udid: udid, deviceSetPath: deviceSetPath, libraries: { [self] in
            guard let lookups = InjectedDylibInstaller.installIfNeeded(.defaultsLookups) else {
                return InjectedDylibs(paths: [])
            }
            return try await SimctlSimulatorInjection().dylibs(on: self).adding(lookups)
        })
    }

    func defaults() -> any Defaults {
        SimctlDefaults(udid: udid, deviceSetPath: deviceSetPath)
    }

    func photos() -> any PhotoLibrary {
        SimctlPhotoLibrary(udid: udid, deviceSetPath: deviceSetPath)
    }

    func watchPairing() -> any WatchPairing {
        SimctlWatchPairing(udid: udid, deviceSetPath: deviceSetPath)
    }
}
