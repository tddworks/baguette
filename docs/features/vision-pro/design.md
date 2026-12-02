---
description: How baguette drives an Apple Vision Pro simulator — why an iPhone's Home (0x33) kills visionOS's backboardd, Home on 0xC8 as Device Hub sends it, and the pose, manipulator and vhmdd surface not built yet.
---

# Vision Pro — design

## Status & scope

**Built** on Xcode 27.2 with the visionOS 27.2 runtime (24N120): the screen
(stream, screenshot, record), Home, and the abilities that send no input,
but for watch pairing. **Not
built:** gaze and pinch (Interact), the camera (Free Look, Pan, Orbit,
Dolly), scenes, immersion, the Digital Crown's turn, the keyboard.

| For | Read |
|---|---|
| using it | [README](README.md) |
| buttons, layouts, holds — the model every device shares | [buttons](../buttons/design.md) |
| a HID target and why an unregistered one kills `backboardd` | [apple-tv](../apple-tv/design.md) |

## The model

```
Simulator (visionOS / xrOS runtime)
└── visionProInput() → VisionProInput ◇     WHAT A VISION PRO IS DRIVEN WITH, over one IndigoConnection ◆
    └── buttons: ButtonLayout
        └── HeadsetButton ◇ "home"          IndigoHIDMessageForButton(0, 1 | 2, 0xC8), down · hold · up
```

`SimulatorDevice` registers, on a visionOS runtime, `buttons` (Home) and the
abilities that send no input, and none of `touch`, `scroll`, `key`, `type`,
`displays`, `hinge`, `carPlay`, `orientation`, `inputSurface`, `shake`,
`watchPairing`.

| Law | Owner |
|---|---|
| A Vision Pro is sent nothing an iPhone's input surface would send (`0x32`, `0x33`, pointer services) | `SimulatorDevice.abilities` |
| Home is button message 0 on the headset's target | `VisionProInput` (`target`, `home`) |
| A button message is released whenever its down was built | `IndigoConnection.pressButton` |

## Why an iPhone's Home crashed it

A visionOS simulator used to get an iPhone's abilities. `press --button home`
sent `IndigoHIDMessageForButton(0, 1|2, 0x33)` after creating a pointer and a
mouse service. `backboardd` logged the press (`Home page:0xC usage:0x40`),
then died on SIGSEGV, every time; each later send answered
`SimDeviceLegacyHIDClient.HIDError.machPortInvalid` until launchd restarted it.

Device Hub's visionOS plugin
(`DeviceKit.framework/PlugIns/VisionDeviceKitExtension.devicekitplugin`,
PalomaSimService-85.0.7) presses it with target `0xC8`:

```
mov w0, #0x0 ; mov w1, #0x1 ; mov w2, #0xc8 ; bl _IndigoHIDMessageForButton
mov w0, #0x0 ; mov w1, #0x2 ; mov w2, #0xc8 ; bl _IndigoHIDMessageForButton
```

Sent that way, it toggles the Home View and `backboardd` keeps its pid
(measured on visionOS 27.2). `0xC8` is 200, the guest's `DigitalDialService`:
Home is the Digital Crown's press.

`0x33` is not an unknown target here: it is the guest's
`MainScreenButtonsService`. Which half of the old path crashed —
the pointer and mouse services it created first, or Home on `0x33` — was
not separated; neither is sent any more.

A tap on `0x32` is safe but does nothing: the guest makes a trackpad service
for it, then removes it, and the app under the point never opens.

## Not built: what Device Hub sends for the rest

| Control | Device Hub sends |
|---|---|
| Interact (gaze and pinch) | `.manipulator`: pinching and touching per hand, a hand matrix, a gaze ray (`gazeFollowsMouse`, `mouseDownPinch`) |
| Free Look, Pan, Orbit, Dolly | `.camera`: a 4×4 camera matrix |
| Digital Crown turn | `IndigoHIDMessageForDigitalDialEvent(±1)` |
| Scenes, immersion, pose | XPC to the guest's `com.apple.vhmdd`: `request_environments`, `set_active_environment`, `change_immersion_level`, `get_pose`, `set_pose` |

SimulatorKit exports none of the Paloma builders; the plugin carries its own
(`IndigoHIDMessageForPalomaPose`, `…PalomaSelection`, `…PalomaCollection`),
each a 0xC0-byte `calloc` it fills by hand.

### The targets visionOS registers

Read out of `-[SimHIDVirtualServiceManager initWithEventSystem:]` in
`CoreSimulator.framework/…/Platforms/xros/…/SimulatorHID`, the `NSNumber`
keys of `allServices` decoded from `__objc_intobj`:

| Target | Service |
|---|---|
| 11… | `GamePadService` |
| 51 (`0x33`) | `MainScreenButtonsService` |
| 60 | `ProximitySensorService` |
| 100 | `ExternalKeyboardService` — the key Apple TV's keyboard uses |
| 200 (`0xC8`) | `DigitalDialService` — Home |
| 300 · 301 · 302 | `PalomaPoseService` · `SelectionStreamService` · `ManipulatorService` |

### The messages

Both share the header every Indigo message has: `[0x18]` u32 `0xA0`,
`[0x1C]` u8 1, `[0x20]` u32 1, `[0x24]` u64 `mach_absolute_time()`,
`[0x30]` u32 target. Floats are little-endian, positions `x y z` (12 bytes),
rotations a quaternion `x y z w` (16 bytes).

**Pose** (`.camera`, target 300): position at `0x54`, rotation at `0x64`
— an `REPoseF` from `REMakePose(cameraMatrix)`. Absolute: identity at the
origin is the default view.

**Collection** (`.manipulator`, target 302; selection 301 the same with
`[0x42]` = 1 and identity hands):

| Offset | Field |
|---|---|
| `0x34` | u32 3 |
| `0x38` · `0x39` · `0x3A` | left: pinching · 2 · touching |
| `0x3B` | u32 3 |
| `0x3F` · `0x40` · `0x41` | right: pinching · 1 · touching |
| `0x42` | u8 selection |
| `0x43` · `0x45` | u16 · u16 (0 from the manipulator) |
| `0x47` · `0x57` | gaze ray: origin, direction |
| `0x67` · `0x77` | first hand: position, rotation |
| `0x87` · `0x97` | second hand: position, rotation |

The pinch/touch order comes from the plugin's own log line, whose arguments
read the same stack slots it passes.

### What was proven on visionOS 27.2

A throwaway probe built these bytes and sent them through
`SimDeviceLegacyHIDClient` — the client baguette already opens:

- **The camera moves.** A pose of yaw 30° turned the view; identity put it
  back. `backboardd` lived throughout.
- **Gaze and pinch select.** Streamed at 60 Hz — 40 frames of gaze, 12 with
  the right hand pinching and touching, 20 released — a gaze straight ahead
  and 0.1 down opened Files from the Home View, twice. A single message
  doesn't; a gaze at the ceiling selects nothing.
- **Aiming is not solved.** No field of view tried reached the icons beside
  Files (horizontal ±0.06 … ±0.175, vertical tangents 0.45 … 1.1). The
  plugin builds its ray from `inverseProjMatrix` and the camera pose; the
  next step is to record the rays Device Hub sends for known clicks, not to
  guess the projection.
