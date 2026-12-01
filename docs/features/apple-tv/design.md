---
description: How baguette drives an Apple TV simulator — the HID targets tvOS's SimulatorHID registers (21 for the remote, 100 for the keyboard), why an iPhone's 0x32/0x33 kill its backboardd, and where each remote usage was measured.
---

# Apple TV — design

## Status & scope

**Built** on Xcode 27.2 with the tvOS 27.2 runtime (24K150): the Siri Remote's
buttons, a paired keyboard, typing, the screen, and the device page — the
`tv` bezel with an on-screen remote. **Not built:** the remote's touch surface
(swipes), game controllers.

| For | Read |
|---|---|
| using it | [README](README.md) |
| buttons, layouts, holds — the model every device shares | [buttons](../buttons/design.md) |
| a HID target and why an unregistered one kills `backboardd` | [carplay](../carplay/design.md) |

## The model

```
Simulator (tvOS runtime)
└── appleTVInput() → AppleTVInput ◇         WHAT AN APPLE TV IS DRIVEN WITH, over one IndigoConnection ◆
    ├── remote: SiriRemote ◇                its remote: a thing with buttons — buttons: ButtonLayout
    │   └── RemoteButton ◇ × 8              home · back · select · up · down · left · right · play-pause;
    │                                       each its consumer usage, down · hold · up, on target 21
    └── keyboard: ExternalKeyboard ◆ : Key  a keyboard paired to it: page 7 on target 100
```

`SimulatorDevice` registers, on a tvOS runtime, `buttons` (the remote's),
`key` and `type` (the keyboard's) — made once, so both ride one connection —
and none of `touch`, `scroll`, `displays`, `hinge`, `carPlay`, `orientation`,
`shake`, `watchPairing`. `Device.input()` takes a device with buttons or keys
and nothing to touch.

| Law | Owner |
|---|---|
| An Apple TV is sent nothing an iPhone's input surface would send (`0x32`, `0x33`, pointer services) | `SimulatorDevice.abilities` (it registers no touch, scroll or displays on tvOS) |
| A remote button goes to the remote service, a key to the keyboard service | `RemoteButton` · `ExternalKeyboard` (`SiriRemote.target`, `ExternalKeyboard.target`) |
| The HID client is opened once and nothing is created first | `IndigoConnection` |
| A device's input is refused only when it has nothing to touch, press or key | `Device.input()` |

## Its chrome, and the page

A tvOS device type's `profile.plist` names no `chromeIdentifier` and lists no
integrated display, so the device page had no definition, never built the
SDK's canvas, and showed no screen. It does carry `supportedProductFamilyIDs
= [3]` — Apple's device-family number for Apple TV — and its
`capabilities.plist` lists one display, `displayType: tvOut`, 1920×1080 at
scale 1 (3840×2160 on the 4K types). `DeviceProfile` reads such a profile as
DeviceKit's `tv` chrome — a nine-slice monitor frame, 8 px a side, shipped in
`tv.devicechrome` though no profile names it — around that TVOut display. A
phone's TVOut (an external screen, 720×480) never sizes a phone: only an
Apple TV's profile reads it.

`definition.json` then carries a `keyboard` part (the keyboard paired to the
TV) and a `remote` part: the layout's `.remote` buttons, in the order of the
remote. The SDK's `Remote` part (`baguette/parts/remote.js`) draws them
beside the TV — a clickpad of four edges and a centre, then Back, TV and
Play/Pause — and sends each press with the envelope the definition gave it
and the time it was held.

| Law | Owner |
|---|---|
| An Apple TV's profile with no chrome takes DeviceKit's `tv` bezel around its TVOut display | `DeviceProfile.parsing` |
| A definition carries a remote only for a device that lays out remote buttons | `SimulatorDefinition.Remote.of(_:)` |

## Why an iPhone's input crashed it

Before this, a tvOS simulator was driven like an iPhone: keys and body buttons
as `IndigoHIDMessageForHIDArbitrary` on `0x32`, Home and Lock as
`IndigoHIDMessageForButton` on `0x33`. tvOS's SimulatorHID
(`CoreSimulator.framework/…/Platforms/appletvos/…/SimulatorHID`) registers
neither, and answers with an assertion that aborts `backboardd`:

```
*** Assertion failure in -[SimHIDVirtualServiceManager serviceForIndigoHIDData:](), SimHIDVirtualServiceManager.m:619
*** Terminating app due to uncaught exception 'NSInternalInconsistencyException', reason:
'Encountered HID event with unexpected target 50 not in known targets: ( 30, 27, 24, 13, 300, 54, … )'
```

Every press after that answers `SimDeviceLegacyHIDClient.HIDError.machPortInvalid`
until the guest restarts it. The known targets were
`[11, 12, 13, 14, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 53, 54, 100, 300, 301, 302]`.

## The targets tvOS registers

Read out of `-[SimHIDVirtualServiceManager initWithEventSystem:]` in the
appletvos SimulatorHID: each service is stored in `allServices` under
`NSNumber` literals in `__DATA_CONST,__objc_intobj`, decoded from the binary.

| Targets | Service | Used |
|---|---|---|
| 21 · 24 · 27 · 30 | `AppleTVRemoteButtonsService` (consumer page 12) | the remote's buttons, on 21 |
| 22 · 25 · 28 · 31 | `AppleTVRemoteDigitizerService` (the touch surface) | not yet |
| 20 · 23 · 26 · 29 | `AppleTVRemoteMotionLiteService` | no |
| 11–14 | `GamePadService` | not yet |
| 100 | `ExternalKeyboardService` (page 7) | keys and typing |
| 300 · 301 · 302 | Paloma pose, selection stream, manipulator | no |

The services are created at boot; nothing has to be asked for first, so the
connection sends no create-service messages (an iPhone's sends the pointer
and mouse services, which on tvOS only add two trackpads, 53 and 54).

## The remote's usages

All `IndigoHIDMessageForHIDArbitrary(21, 12, usage, 1|2)`, measured on tvOS
27.2 against Settings, each confirmed by screenshot:

| Button | Usage | HID name | Seen |
|---|---|---|---|
| `home` | `0x40` | Menu | any screen → the Home screen |
| `back` | `0x46` | Menu Escape | Profiles and Accounts → Settings → Home |
| `select` | `0x41` | Menu Pick | opens the focused row |
| `up` / `down` / `left` / `right` | `0x42`–`0x45` | Menu Up … Right | focus moves one row |
| `play-pause` | `0xCD` | Play/Pause | accepted; nothing to play in Settings |

On target 100, `Enter` (`0x28`) selects and `Escape` (`0x29`) goes back.

### Dead ends

- **`0x86` (Channel) for Back.** It looked like it went back once; that frame
  was also what a select that never landed looks like. Retested, it does
  nothing.
- **`0x224` (AC Back).** Nothing, from a screen two levels deep.
- **Treating the TV button as a system action** ("go home") separate from the
  remote's button: on an Apple TV, Home *is* a press of the remote's TV
  button — the layout lays it out once, as `home`.

## Known limits

- **Device Hub** — with its `dtuhidd` attached (`com.apple.coredevice.dtuhidd.active`
  1), `ExternalKeyboardService` (100) drops every key while
  `AppleTVRemoteButtonsService` (21) keeps delivering, measured on tvOS 27.2.
  `heal` reclaims it as on iOS; it waits for PineBoard, the tvOS home screen,
  where iOS waits for SpringBoard.

- **The touch surface** (`AppleTVRemoteDigitizerService`, 22) isn't driven:
  no swipes, no scrubbing. Clicking the edges moves focus the same way.
- **Siri** (`0xCF` on the remote) is not tried; on iOS every Siri path crashes
  `backboardd`, so it isn't offered.
- **Game controllers** (`GamePadService`, 11–14; SimulatorKit exports
  `IndigoHIDMessageForGameControllerEvent`) are not built.
- **The page's toolbar** still offers App Switcher (it shows every device
  with buttons the same Home / App Switcher pair); an Apple TV refuses it by
  name.
