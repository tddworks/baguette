# Changelog

All notable changes to baguette will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

For releases prior to this changelog, see the
[GitHub Releases](https://github.com/tddworks/baguette/releases) page.

## [Unreleased]

### Fixed

- After **Start** on the camera card, taking a photo in an app that reads its `resolvedSettings` (react-native-vision-camera's `capturePhoto` does) returns the photo instead of crashing the app. → [docs](docs/features/camera/README.md) ([#212](https://github.com/tddworks/baguette/pull/212))
- The camera card's **Start** with a portrait source gives apps that crop the photo themselves (expo-camera's `takePictureAsync` does) a portrait photo, instead of a landscape strip from its middle. → [docs](docs/features/camera/README.md#gotchas) ([#213](https://github.com/tddworks/baguette/pull/213))
- After **Start** on the camera card, an app built on react-native-vision-camera 5 shows the source, reads its frames and takes photos, instead of crashing as its camera opens. → [docs](docs/features/camera/README.md#gotchas) ([#121](https://github.com/tddworks/baguette/issues/121))

---

## [0.5.9] - 2026-12-09

### Added

- On a cabled iPhone using Baguette's CarPlay receiver, the CarPlay pane's **Standard | HomeView** screen choice (and `render-3d --device homeview`) shows CarPlay inside a 3D HomeView, drawn by the phone at HomeView's square 1088×1088 screen. → [docs](docs/features/homeview/README.md) ([#197](https://github.com/tddworks/baguette/pull/197))

### Fixed

- The release binary touches a cabled iPhone and runs `describe-ui` on it, instead of saying "CoreDevice is not available on this Mac": releases were built without the phone path. → [docs](docs/features/real-devices/README.md) ([#206](https://github.com/tddworks/baguette/issues/206))
- On a simulator's home screen, the device page's accessibility inspector picks out each icon under the pointer, instead of outlining the whole screen. → [docs](docs/features/accessibility/README.md) ([#207](https://github.com/tddworks/baguette/pull/207))

---

## [0.5.8] - 2026-12-04

### Added

- On a Vision Pro's device page, the trackpad moves the space as Device Hub's does in every mode: two fingers slide it, a pinch moves into or out of it. → [docs](docs/features/vision-pro/README.md#move-the-camera) ([#195](https://github.com/tddworks/baguette/pull/195))
- On a Vision Pro simulator, `tap`, `swipe`, `pinch`, `pan` and the device page's Interact mode reach its UI as the wearer looking and pinching: a click opens an app, a drag scrolls or moves a window, two fingers zoom. → [docs](docs/features/vision-pro/README.md#touch-it) ([#195](https://github.com/tddworks/baguette/pull/195))
- On a Vision Pro simulator, the device page's Free look, Pan, Orbit and Dolly buttons move its camera as Device Hub's do, and `baguette viewpoint` puts the head at a pose from a script. → [docs](docs/features/vision-pro/README.md#move-the-camera) ([#194](https://github.com/tddworks/baguette/pull/194))

### Fixed

- A two-finger trackpad pan on the device page draws both fingertips moving with the fingers, instead of the second mirrored around the cursor. ([#195](https://github.com/tddworks/baguette/pull/195))
- A Vision Pro's device page streams its view, framed in DeviceKit's `tv` bezel, instead of saying "Unavailable". → [docs](docs/features/vision-pro/README.md#gotchas) ([#194](https://github.com/tddworks/baguette/pull/194))

---

## [0.5.7] - 2026-12-03

### Added

- `baguette fingers` and a `fingers` gesture: one to five fingers at once, so a simulator, foldable or iPhone can take an app's three-finger swipe or four-finger spread; a device without a hand refuses it by name. → [docs](docs/features/touches/README.md#several-fingers)

### Fixed

- Release archives and Homebrew installs bundle required `@rpath` Swift compatibility dylibs (such as `libswiftCompatibilitySpan.dylib`) beside `Baguette` and strip CI runner `LC_RPATH` entries so the binary launches cleanly on macOS 15. ([#192](https://github.com/tddworks/baguette/issues/192))
- `baguette press --button home` on a Vision Pro simulator toggles the Home View instead of crashing its input; touch, keys and an iPhone's buttons are refused by name. → [docs](docs/features/vision-pro/README.md) ([#188](https://github.com/tddworks/baguette/pull/188))
- `/devices/<udid>/definition.json` states the device's screen in points (`screen.points`): Apple Watch Series 10 (46mm) is 208×248, not its bezel art's 458×538, and the page sizes gestures in points. → [docs](docs/features/baguette-sdk/README.md#two-units-points-and-bezel-art) ([#189](https://github.com/tddworks/baguette/pull/189))

---

## [0.5.6] - 2026-12-01

### Changed
* fix(apple-tv): observe TVOut screen as unrotated for accessibility by @EYHN in https://github.com/tddworks/baguette/pull/187

---

## [0.5.5] - 2026-12-01

### Changed
- Breaking: `/devices.json` lists a device's buttons as the `buttons` ability instead of `press`; a client checking for `press` checks for `buttons`. → [docs](docs/features/buttons/README.md) ([#186](https://github.com/tddworks/baguette/pull/186))
- `baguette press` and the `button` message take only the device's own buttons and refuse others by name (`can't do …`): a watch no longer takes `power` or `volume-*`, nor an iPhone the crown, and the bezel draws only buttons it can press. → [docs](docs/features/buttons/README.md) ([#186](https://github.com/tddworks/baguette/pull/186))

### Fixed
- Driving an Apple TV simulator no longer kills it: `tap`, `swipe` and an iPhone's buttons are refused by name instead of crashing its backboardd. → [docs](docs/features/apple-tv/README.md) ([#186](https://github.com/tddworks/baguette/pull/186))
- A plugin's panel opens over the device's screen instead of behind it when the screen reaches the right rail, as in a narrow window or on a Mac display.
- A Mac display that has gone to sleep stays in `list --mac` and on the devices list, and opening its page or driving it wakes it, instead of the display disappearing until someone touches the Mac.

### Added
- An Apple TV's device page shows its screen in the TV bezel with a Siri Remote beside it to click, and the arrow keys, `Enter` and `Escape` reach it. → [docs](docs/features/apple-tv/README.md) ([#186](https://github.com/tddworks/baguette/pull/186))
- `baguette press` drives an Apple TV simulator's Siri Remote — `up`/`down`/`left`/`right`, `select`, `back`, `home`, `play-pause` — and `key` / `type` its keyboard: arrows move focus, `Enter` selects, `Escape` goes back. → [docs](docs/features/apple-tv/README.md) ([#186](https://github.com/tddworks/baguette/pull/186))
- The devices list marks a Mac display `Asleep`, `Locked`, or both, instead of `Running`: `/devices.json` carries it as the display's `status`.

---

## [0.5.4] - 2026-11-30

### Fixed
- A simulator's CarPlay screen streams within about a second of being attached, instead of after five to ten: the dashboard comes up on the live picture. → [docs](docs/features/carplay/design.md)
- A simulator CarPlay car left half-attached — its screen plugged in but no dashboard, after baguette stopped mid-attach — is finished on the next attach instead of streaming black. → [docs](docs/features/carplay/design.md)
- The CarPlay pane beside a device fills its share of the window again (42% of the width, up to 720px), instead of shrinking to a third of that when the toolbar was long.

---

## [0.5.3] - 2026-11-29

### Changed
- Native USB CarPlay can use an identity provisioned into the build; leave the optional custom folder empty to connect. Identity files stay out of source control. → [docs](docs/features/carplay/identity.md)
- **Attach a CarPlay display** and `--display carplay` work on Xcode 27 without Simulator.app: baguette plugs a CarPlay car into the iPhone simulator, touch included. A failed attach says what failed instead of asking for Automation access. → [docs](docs/features/carplay/README.md)

### Fixed
- CarPlay Simulator recognizes plain iPhone window titles, follows moving windows while connecting, reconnects the selected phone without restarting the app, and explains missing Screen Recording permission. → [docs](docs/features/carplay/README.md)

### Added
- Choose Baguette USB or Apple CarPlay Simulator from the CarPlay rail popover; selection and identity folder are remembered per iPhone. → [docs](docs/features/carplay/README.md)
- Native USB CarPlay for physical iPhones, using a user-supplied accessory identity and the existing CarPlay display pipeline. Select with `BAGUETTE_CARPLAY_RECEIVER=native`. → [docs](docs/features/carplay/README.md)
- An iPhone on a cable shows its CarPlay too: its page's **CarPlay** slot (and `--display carplay`) streams and taps Apple's CarPlay Simulator, the car for a real phone. → [docs](docs/features/carplay/README.md)

---

## [0.5.2] - 2026-11-27

### Changed
- The live view stays current: a WebSocket viewer a few frames behind skips to the next keyframe instead of queueing up to 32 MiB of lag, and the page asks for a keyframe as soon as its decoder loses the picture. → [docs](docs/features/stream/design.md)
- A live view (WebSocket or WebRTC) whose video encoder stops answering recovers on its own: after 1.5 s the stream opens a fresh encoder session and resumes from a keyframe instead of freezing. → [docs](docs/features/stream/design.md#an-encoder-that-stops-answering--both-viewers)
- MJPEG keeps up on a LAN or phone: each viewer gets the newest image, never a queue, `serve` starts it at half size and 30 fps (an eighth of the bytes), and the page paints images in order. → [docs](docs/features/stream/design.md#mjpeg--the-newest-image-and-only-it)

---

## [0.5.1] - 2026-11-26

### Changed
- `HingeControl` is now four programs, one per Apple subsystem: `CoreMotionAngle`, `DeviceHubControls`, `HIDButtons`, `AXPFrontmost`. Verbs and output are unchanged; each builds and fails on its own. → [design](docs/features/injected-programs/design.md)
- `CoreSimulators(injectedPrograms:)` takes a library host's copy of each program (`InjectedPrograms`). `CoreSimulators(hingeControl:)` still works for this release, deprecated: the one binary answers every program's verbs.
- `BAGUETTE_HINGECONTROL_TOOL` is replaced by one override per program: `BAGUETTE_COREMOTIONANGLE_TOOL`, `BAGUETTE_DEVICEHUBCONTROLS_TOOL`, `BAGUETTE_HIDBUTTONS_TOOL`, `BAGUETTE_AXPFRONTMOST_TOOL`.
- `HingeControlReply` is `InjectedProgramReply`, and `HingeAngle.parse(hingeControlLine:)` is `parse(coreMotionAngleLine:)`; the old names stay, deprecated.
- A key that fails on a foldable says `HIDButtons` failed, no longer a hinge error.

### Fixed
- On a foldable whose lit panel Core Device couldn't name, the fresh hinge read now uses a library host's own `CoreMotionAngle` rather than looking only for the CLI's.
- `describe-ui` on an Apple Watch (or another guest that isn't iOS) no longer fails with a dyld error. The `HingeControl` guest helper is built for the iOS simulator, so it isn't spawned in other guests, and a read keeps what the host bridge read when the helper can't run.

---

## [0.5.0] - 2026-11-26

### Added
- `describe-ui` gives an element its `nodeId` (one element across reads), a switch the `activationPoint` its knob is at, and a wide slider its `sliderTrack`; each only where it applies. → [docs](docs/features/accessibility/design.md#where-to-act-on-an-element)
- `Accessibility.adjust(_:by:)`: step a slider, stepper or picker through accessibility, read back after each step. `describe-ui` marks such elements `"adjustable"` with their `adjustmentActions`. → [docs](docs/features/accessibility/design.md#stepping-a-control)
- `Device.render3D` / `snapshot3D`: a device on its 3D model as it stands, in the library — the models and renderer are the caller's. `render-3d --udid` and `POST /devices/:udid/render-3d.png` go through it, so an iPhone Duo is posed at its hinge with its picture on the panel it lights.
- `CoreSimulators(hingeControl:)`: a library host hands its own copy of `HingeControl`, the guest helper, to the simulators it lists.

### Removed
- `BaguetteResources` (new in 0.4.0): a process-wide folder every lookup read. A host now hands each file to what uses it: `CoreSimulators(hingeControl:)`, and `LiveDeviceModels(rootURLs:)` for 3D models.

### Fixed
- iPhone Duo renders in 3D with Xcode 27.0 selected: its model ships only in Xcode 27.1 and later, and is now found in any installed Xcode, the selected one first. Before, the render failed with `localAssetNotFound`.
- iPhone Duo: the lit panel is the one Core Device reports, not the one the hinge angle suggests. After a fold in small steps the cover stayed lit at 100°, where the 90° rule bound the dark panel: a black screen, touches lost. → [docs](docs/features/iphone-duo/design.md#the-hinge)

## Older releases

[0.4](docs/changelog/0.4.md) · [0.3](docs/changelog/0.3.md) · [0.2](docs/changelog/0.2.md) · [0.1](docs/changelog/0.1.md)

[Unreleased]: https://github.com/tddworks/baguette/compare/v0.5.9...HEAD
[0.5.9]: https://github.com/tddworks/baguette/compare/v0.5.8...v0.5.9
[0.5.8]: https://github.com/tddworks/baguette/compare/v0.5.7...v0.5.8
[0.5.7]: https://github.com/tddworks/baguette/compare/v0.5.6...v0.5.7
[0.5.6]: https://github.com/tddworks/baguette/compare/v0.5.5...v0.5.6
[0.5.5]: https://github.com/tddworks/baguette/compare/v0.5.4...v0.5.5
[0.5.4]: https://github.com/tddworks/baguette/compare/v0.5.3...v0.5.4
[0.5.3]: https://github.com/tddworks/baguette/compare/v0.5.2...v0.5.3
[0.5.2]: https://github.com/tddworks/baguette/compare/v0.5.1...v0.5.2
[0.5.1]: https://github.com/tddworks/baguette/compare/v0.5.0...v0.5.1
[0.5.0]: https://github.com/tddworks/baguette/compare/v0.4.0...v0.5.0
