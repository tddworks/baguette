// swift-tools-version: 6.1

import Foundation
import PackageDescription

// CoreDevice (Xcode's private device stack) is weak-linked when this Mac has
// it, so Swift binds its symbols directly with @_silgen_name. Both install
// names are absolute and outside Xcode.app, unlike SimulatorKit below, and a
// weak link lets a Mac without them still launch: `CoreDeviceFramework`
// checks before any call. A machine that builds without CoreDevice compiles
// the phone touch path out (no COREDEVICE define).
let coreDeviceHome = "/Library/Developer/PrivateFrameworks"
let universalHIDHome = coreDeviceHome + "/CoreDevice.framework/Versions/A/Frameworks"
let hasCoreDevice = FileManager.default.fileExists(atPath: coreDeviceHome + "/CoreDevice.framework/CoreDevice")
    && FileManager.default.fileExists(atPath: universalHIDHome + "/UniversalHID.framework/UniversalHID")
// A phone's media stream is newer CoreDevice API than the rest: some Macs'
// CoreDevice (a CI runner's, 2026-11-20) doesn't export it. Those symbols
// are weak-linked in Swift (`@_weakLinked`) and left for dyld to resolve
// (`-U`), so the build links either way and `RemoteDevice.startMediaStream`
// checks they're there before calling. Async methods are referenced through
// their async function pointers (`…Tu`).
let mediaStreamSymbols = [
    "$s10CoreDevice20MediaStreamFunctionsV6deviceAcA06RemoteB0C_tcfC",
    "$s10CoreDevice20MediaStreamFunctionsV05mediaD11SupportInfoAA0bcD0V0gH8ResponseVvg",
    "$s10CoreDevice20MediaStreamFunctionsV05mediaD11SupportInfoAA0bcD0V0gH8ResponseVvgTu",
    "$s10CoreDevice20MediaStreamFunctionsV05startcD04withAA0bcD0V13StartResponseVAG0H7RequestV_tYaKF",
    "$s10CoreDevice20MediaStreamFunctionsV05startcD04withAA0bcD0V13StartResponseVAG0H7RequestV_tYaKFTu",
]
let coreDeviceLinking: [LinkerSetting] = hasCoreDevice ? [.unsafeFlags([
    "-F", coreDeviceHome, "-Xlinker", "-weak_framework", "-Xlinker", "CoreDevice",
    "-F", universalHIDHome, "-Xlinker", "-weak_framework", "-Xlinker", "UniversalHID",
] + mediaStreamSymbols.flatMap { ["-Xlinker", "-U", "-Xlinker", "_" + $0] })] : []
let coreDeviceDefine: [SwiftSetting] = hasCoreDevice ? [.define("COREDEVICE")] : []

// SimulatorKit + CoreSimulator are deliberately NOT linked here. Nothing
// in Sources/ does `import SimulatorKit` / `import CoreSimulator` — the
// Swift code reaches into them via `NSClassFromString` + `dlsym` (see
// `CoreSimulators.loadFrameworks()` and `IndigoHIDInput.warmUp()`),
// after discovering the active Xcode through `xcode-select -p`.
//
// Linking them at build time would bake LC_LOAD_DYLIB entries that dyld
// must resolve before `main()` runs, which fails for users whose Xcode
// lives anywhere other than `/Applications/Xcode.app` (issue #1). The
// runtime dlopen path already handles every install location correctly.
let package = Package(
    name: "Baguette",
    platforms: [.macOS(.v15)],
    products: [
        // The CLI: `baguette` and `baguette serve`.
        .executable(name: "baguette", targets: ["Baguette"]),
        // The library for a host that drives devices itself (SimKit):
        // the device model and every device family, without the CLI or
        // the HTTP server. Its one public face is `BaguetteKit`.
        .library(name: "BaguetteKit", targets: ["BaguetteKit"]),
        // A phone on a cable live through Xcode's CoreDevice: its screen,
        // touch and tunnel, as `CoreDeviceAccess.live`. Its own product
        // because CoreDevice is weak-linked with linker flags SwiftPM accepts
        // only from a dependency pinned by revision, branch or path —
        // BaguetteKit, without it, can be pinned by version.
        .library(name: "BaguetteCoreDevice", targets: ["BaguetteCoreDevice"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.7.1"),
        // `@Mockable` auto-generates `MockXxx` classes from `@Mockable`
        // protocols under the `MOCKING` compilation condition.
        .package(url: "https://github.com/Kolos65/Mockable", from: "0.4.0"),
        // HTTP + WebSocket server for `baguette serve`.
        .package(url: "https://github.com/hummingbird-project/hummingbird.git", from: "2.22.0"),
        .package(url: "https://github.com/hummingbird-project/hummingbird-websocket.git", from: "2.6.0"),
        // BoringSSL, for a WebRTC viewer's DTLS-SRTP handshake: the only
        // DTLS on macOS that exports SRTP keys. Already in the graph through
        // Hummingbird; imported as its C module, CNIOBoringSSL.
        .package(url: "https://github.com/apple/swift-nio-ssl.git", from: "2.37.6"),
    ],
    targets: [
        // The one CoreDevice call Swift can't spell: a typed-throws send
        // whose error slot sits before the type metadata. Everything else
        // is Swift (Devices/iPhone/Internal/Kit).
        .target(
            name: "CoreDeviceABI",
            path: "Sources/CoreDeviceABI"
        ),
        // WebRTC, sending: encoded H.264 frames in, a browser's session out —
        // signaling, ICE-lite, DTLS-SRTP, RTP and RTCP, pacing, resends and
        // congestion control. Knows nothing of devices; its own SwiftPM
        // package later.
        .target(
            name: "WebRTCKit",
            dependencies: [
                .product(name: "Mockable", package: "Mockable"),
                .product(name: "NIOSSL", package: "swift-nio-ssl"),
            ],
            path: "Sources/WebRTCKit",
            swiftSettings: [
                .define("MOCKING", .when(configuration: .debug)),
            ]
        ),
        // What a device is: its id, kind and state, how it looks (Chrome)
        // and what it can do (Abilities) — the roles and their values. The
        // innermost context: it depends on nothing of baguette's.
        .target(
            name: "BaguetteDevice",
            dependencies: [
                "WebRTCKit",
                .product(name: "Mockable", package: "Mockable"),
            ],
            path: "Sources/Device",
            swiftSettings: [
                .define("MOCKING", .when(configuration: .debug)),
            ]
        ),
        // Every device family — simulators, phones on a cable, companion
        // phones, Android, this Mac — each with its source and adapters
        // (docs/features/devices/design.md). Families never import each
        // other; the CLI and BaguetteKit both reach them through here.
        .target(
            name: "BaguetteDeviceFamilies",
            dependencies: [
                "BaguetteDevice",
                "WebRTCKit",
                .product(name: "NIOSSL", package: "swift-nio-ssl"),
                .product(name: "Mockable", package: "Mockable"),
            ],
            path: "Sources/Devices",
            swiftSettings: [
                .define("MOCKING", .when(configuration: .debug)),
            ],
            linkerSettings: [
                .linkedFramework("IOSurface"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("VideoToolbox"),
            ]
        ),
        // Xcode's CoreDevice, bound with `@_silgen_name` and weak-linked:
        // the one target with CoreDevice's linker flags. The iPhone family
        // reaches it only through the `CoreDeviceAccess` a host passes it.
        .target(
            name: "BaguetteCoreDevice",
            dependencies: [
                "BaguetteDeviceFamilies",
                "CoreDeviceABI",
            ],
            path: "Sources/CoreDevice",
            swiftSettings: coreDeviceDefine,
            linkerSettings: coreDeviceLinking
        ),
        // What a package that depends on the `BaguetteKit` product
        // imports: the device model and the device families, re-exported.
        .target(
            name: "BaguetteKit",
            dependencies: [
                "BaguetteDevice",
                "BaguetteDeviceFamilies",
            ],
            path: "Sources/BaguetteKit"
        ),
        .executableTarget(
            name: "Baguette",
            dependencies: [
                "BaguetteDevice",
                "BaguetteDeviceFamilies",
                "BaguetteCoreDevice",
                "WebRTCKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "Mockable", package: "Mockable"),
                .product(name: "Hummingbird", package: "hummingbird"),
                .product(name: "HummingbirdWebSocket", package: "hummingbird-websocket"),
            ],
            // The two ways in (Commands, Server) and the plugins, around
            // the one `@main` in Sources/Baguette, which also keeps the
            // resources. The device families are their own target.
            path: "Sources",
            // Their own targets; listed so this one doesn't warn about them.
            exclude: ["Device", "Devices", "CoreDevice", "BaguetteKit", "CoreDeviceABI", "WebRTCKit"],
            sources: ["Baguette/RootCommand.swift", "Commands", "Server", "Plugins"],
            resources: [
                // Static HTML/CSS/JS for `baguette serve`. Each file is
                // self-contained — open in a browser via file:// for a
                // design preview without booting the server.
                .copy("Baguette/Resources/Web"),
                // Data-driven 3D device definitions. Large USDZ assets are
                // downloaded from their declared source and SHA-256 verified.
                .copy("Baguette/Resources/Models3D"),
                // Plugins baguette ships (the reference accessibility
                // audit). Resolved at runtime by `PluginRoot`, the same
                // three-step lookup `WebRoot` uses for the web assets.
                .copy("Baguette/Resources/Plugins"),
                // iOS-Simulator dylib (vendored under `VirtualCamera/`,
                // built by `VirtualCamera/build.sh` and staged here by
                // the top-level `build.sh`). `InjectedDylibInstaller`
                // resolves the bundle path at runtime.
                .copy("Baguette/Resources/VirtualCamera"),
                // The motion counterpart — answers CMMotionActivityManager,
                // CMPedometer and CMMotionManager from the intent baguette
                // publishes. Same build-and-stage path, same installer.
                .copy("Baguette/Resources/VirtualMotion"),
                // The network counterpart — conditions an app's own
                // URLSession traffic from the condition baguette publishes.
                // Same build-and-stage path, same installer.
                .copy("Baguette/Resources/VirtualNetwork"),
                // Lets an app baguette launches say which preferences it
                // looks up. Same build-and-stage path, same installer, but
                // handed to one launch rather than armed device-wide.
                .copy("Baguette/Resources/DefaultsLookups"),
                // Patches the guest's CarPlay app for the methods the
                // simulator's CarKit lacks. Same build-and-stage path, same
                // installer; armed device-wide when CarPlay is attached.
                .copy("Baguette/Resources/CarPlaySupport"),
                // Optional build-provisioned accessory identity. The source
                // snapshot contains only its README; keys stay out of Git.
                .copy("Baguette/Resources/CarPlayIdentity"),
                // The programs spawned in the guest (`simctl spawn`), one per
                // Apple subsystem they drive: not dylibs but executables.
                // Same build-and-stage path, same installer
                // (docs/features/injected-programs/design.md).
                .copy("Baguette/Resources/CoreMotionAngle"),
                .copy("Baguette/Resources/DeviceHubControls"),
                .copy("Baguette/Resources/HIDButtons"),
                .copy("Baguette/Resources/AXPFrontmost"),
            ],
            swiftSettings: [
                // MOCKING is debug-only; release strips mock code entirely.
                .define("MOCKING", .when(configuration: .debug)),
            ],
            linkerSettings: [
                .linkedFramework("IOSurface"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreVideo"),
                    .linkedFramework("SceneKit"),
                .linkedFramework("ImageIO"),
                .linkedFramework("VideoToolbox"),
            ]
        ),
        .testTarget(
            name: "BaguetteKitTests",
            dependencies: [
                "BaguetteKit",
                .product(name: "Mockable", package: "Mockable"),
            ],
            path: "Tests/BaguetteKitTests",
            swiftSettings: [
                .define("MOCKING"),
            ]
        ),
        .testTarget(
            name: "WebRTCKitTests",
            dependencies: [
                "WebRTCKit",
                .product(name: "Mockable", package: "Mockable"),
            ],
            path: "Tests/WebRTCKitTests",
            swiftSettings: [
                .define("MOCKING"),
            ]
        ),
        .testTarget(
            name: "BaguetteTests",
            dependencies: [
                "Baguette",
                "BaguetteDevice",
                "BaguetteDeviceFamilies",
                "WebRTCKit",
                .product(name: "Mockable", package: "Mockable"),
                // In-process router + socket drivers for the serve routes.
                // Test target only: the release binary never links them.
                .product(name: "HummingbirdTesting", package: "hummingbird"),
                .product(name: "HummingbirdWSTesting", package: "hummingbird-websocket"),
            ],
            path: "Tests/BaguetteTests",
            resources: [
                // Pre-encoded H.264 clips for `AVVideoDecoderTests`. The
                // decoder needs a real asset, but synthesising one at test
                // time means encoding H.264 on whatever runs the suite —
                // and a CI runner with no usable VideoToolbox encoder
                // stalls the write instead of failing it.
                .copy("Fixtures"),
            ],
            swiftSettings: [
                .define("MOCKING"),
            ]
        ),
    ]
)
