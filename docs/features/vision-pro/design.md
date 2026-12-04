---
description: How baguette drives an Apple Vision Pro simulator — Home on 0xC8, the camera as a whole head pose on target 300, touch as gaze and pinching hands on 302 (the aim, the hand slots), and the vhmdd surface not built yet.
---

# Vision Pro — design

## Status & scope

**Built** on Xcode 27.2 with the visionOS 27.2 runtime (24N120): the screen
(stream, screenshot, record), Home, the camera (Free Look, Pan, Orbit,
Dolly, reset), touch as gaze and pinch (Interact: tap, drag, two-hand pinch
and pan), and the abilities that send no input, but for watch pairing.
**Not built:** scenes, immersion, the Digital Crown's turn, the keyboard.

| For | Read |
|---|---|
| using it | [README](README.md) |
| buttons, layouts, holds — the model every device shares | [buttons](../buttons/design.md) |
| a HID target and why an unregistered one kills `backboardd` | [apple-tv](../apple-tv/design.md) |

## The model

```
Simulator (visionOS / xrOS runtime)
└── visionProInput() → VisionProInput ◇     WHAT A VISION PRO IS DRIVEN WITH, over one IndigoConnection ◆
    ├── buttons: ButtonLayout
    │   └── HeadsetButton ◇ "home"          IndigoHIDMessageForButton(0, 1 | 2, 0xC8), down · hold · up
    ├── viewpoint → HeadsetViewpoint ◆      DEVICE HUB'S CAMERA, one per device (forDevice)
    │   ├── move(ViewpointMove ◇)           look · pan · orbit · dolly · reset, from the last pose placed
    │   ├── place(HeadPose ◇)               absolute — `baguette viewpoint`
    │   └── PalomaPose ◇                    the 0xC0 bytes on target 300, stamped and sent
    └── hands → HeadsetHands ◆ (Touch)      DEVICE HUB'S INTERACT, one per device, seeing from the viewpoint's pose
        ├── GazeRay ◇                       HeadPose.gaze(through:on:focalLength:) — f = 0.505 × width
        └── PalomaHands ◇                   gaze + left and right HeadsetHand ◇, 0xC0 bytes on target 302
```

`ViewpointDrag ◇` (the `viewpoint` gesture) turns points dragged on the
screen into a `ViewpointMove` in degrees and metres; `HeadPose` does the
arithmetic (`looked`, `panned`, `orbited`, `dollied`).

`SimulatorDevice` registers, on a visionOS runtime, `buttons` (Home), `viewpoint`,
`touch` (the hands) and the abilities that send no input, and none of `hand`, `scroll`, `key`, `type`,
`displays`, `hinge`, `carPlay`, `orientation`, `inputSurface`, `shake`,
`watchPairing`.

| Law | Owner |
|---|---|
| A Vision Pro is sent nothing an iPhone's input surface would send (`0x32`, `0x33`, pointer services) | `SimulatorDevice.abilities` |
| Home is button message 0 on the headset's target | `VisionProInput` (`target`, `home`) |
| A button message is released whenever its down was built | `IndigoConnection.pressButton` |
| The headset is sent a whole pose; the last one confirmed is where the next move starts | `HeadsetViewpoint` |
| How far a drag turns or moves the camera | `ViewpointDrag` |
| No roll; pitch within ±89° | `HeadPose` |
| The pose's bytes | `PalomaPose` |
| A pixel's gaze: a pinhole of focal length 0.505 × the view's width, turned with the head | `HeadsetHands.focalRatio` · `HeadPose.gaze` |
| A touch is a gaze held where the pinch began and a hand moved as far as the finger (2.5 mm a point) | `HeadsetHands` |
| The hands' bytes: left in the first slot, right in the second, never touching | `PalomaHands` |

## Its frame on the page

The device type's `profile.plist` names no `chromeIdentifier`, and DeviceKit
has no headset bezel, so `definition.json` answered 404 `needsChrome` and the
device page showed "Unavailable" and never streamed. As for an Apple TV,
`DeviceProfile.parsing` gives a profile in family 7 (Reality) DeviceKit's
`tv` monitor frame, around the `integrated` display `capabilities.plist`
lists: 3840×2160 at scale 2, so 1920×1080 points. Device Hub draws a bare
panel; the `tv` frame is the nearest DeviceKit has.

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

## The camera

Device Hub's Free Look, Pan, Orbit and Dolly all send one thing, `.camera`:
a 4×4 matrix it turns into an `REPoseF` and sends as a pose message on
target 300 (byte layout [below](#the-messages)). The pose is absolute, and
the guest can't be asked for it over Indigo (`vhmdd`'s `get_pose` is XPC,
not built), so `HeadsetViewpoint` remembers the last pose the simulator
confirmed and moves on from it. One per device, for as long as baguette
runs: a move made in Device Hub meanwhile isn't seen, and the next move here
jumps back to baguette's pose. `baguette viewpoint` runs in a process of its
own, so it only places absolute poses.

Measured on visionOS 27.2: a positive yaw (a quaternion about +Y) turns the
view **left**; a positive z steps **back**; identity is the default view;
`backboardd` kept its pid through every pose. That is right-handed, Y up,
facing −Z, as RealityKit. `HeadPose` keeps yaw then pitch, no roll: none of
Device Hub's controls rolls, and capping pitch at ±89° keeps a drag from
flipping the view.

Not measured against Device Hub: how far its drags go, which way each mode
moves, and Orbit's pivot. baguette's own: every mode grabs the world (what
is under the pointer follows it); a drag across the whole screen is 90° of
Free Look, 1 m of Pan, 180° (across) or 90° (down) of Orbit, and 2 m of
Dolly (down); Orbit circles the point 1 m ahead. Recording Device Hub's
poses for known drags (lldb on its `.camera` send) would settle them.

## Touch: gaze and pinch

Device Hub's Interact sends `.manipulator` frames (target 302): which hand
pinches, where each hand is, and a gaze ray. `HeadsetHands` plays baguette's
`Touch` that way, so `tap`, `swipe`, `pinch`, `pan`, the page's pointer and
`touch1` / `touch2` all reach a Vision Pro:

| Touch | Frames, a sixtieth of a second apart |
|---|---|
| tap | gaze through the point, 10 frames; the right hand pinching 2 (or the tap's duration); 5 released |
| one finger down · move · up | gaze fixed where it went down; the right hand pinches and moves along the head's right and up as far as the finger, 2.5 mm a point; released where it lifts |
| two fingers | both hands pinch, each following its finger (the left hand the finger further left); gaze between them. Spread is a zoom, moving together a pan |

**The aim** was measured, not guessed: turning the camera 5° with
`viewpoint` shifted the image 171 px across and 168 px down on the
3840×2160 frame, so f = shift / tan 5° ≈ 1,940 px — 0.505 of the width, a
field of view of about 89° × 58°. A pixel's gaze is then
`(x − w/2, h/2 − y, f)` along the head's right, up and ahead. The first
probe's guesses (±0.06 … ±0.175 across) fell short of icons at 0.219.

**What Device Hub sends**, read from its debug log while it ran (the
matrix and gaze are redacted as `<private>`, and macOS refuses a debugger
on Device Hub): a click pinches for 1–3 frames; a drag holds the pinch while
the mouse moves; frames go only when the mouse moves; **touching is never
set**; only the right hand pinches for a mouse.

**Proven on visionOS 27.2** with Device Hub quit (its hover frames override
any other sender's): a tap opened Safari, Photos and Files; a drag on a
window's grabber moved the window; a drag on a list scrolled it (0.1 m of
hand ≈ 80 px on the 3840 px frame); both hands spread zoomed a web page,
and moved together scrolled it. Two things decided it: the **right hand is
the second slot** (`0x87`), and **touching must stay clear** — set, as the
first probe set it, a drag became a long press. A pinch on a window behind
others only brings it forward, as on the device.

## Not built: what Device Hub sends for the rest

| Control | Device Hub sends |
|---|---|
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

**Pose** (`.camera`, target 300): position at `0x54` (padded to 16 bytes),
rotation at `0x64` — an `REPoseF` from `REMakePose(cameraMatrix)`. Absolute:
identity at the origin is the default view. Built by `PalomaPose`.

**Collection** (`.manipulator`, target 302; selection 301 the same with
`[0x42]` = 1 and identity hands):

| Offset | Field |
|---|---|
| `0x34` | u32 3 |
| `0x38` · `0x39` · `0x3A` | left: pinching · 2 · touching (always 0) |
| `0x3B` | u32 3 |
| `0x3F` · `0x40` · `0x41` | right: pinching · 1 · touching (always 0) |
| `0x42` | u8 selection |
| `0x43` · `0x45` | u16 · u16 (0 from the manipulator) |
| `0x47` · `0x57` | gaze ray: origin, direction |
| `0x67` · `0x77` | left hand: position, rotation |
| `0x87` · `0x97` | right hand: position, rotation |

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
- **Aiming**, first guessed and missed, was then measured — see
  [Touch: gaze and pinch](#touch-gaze-and-pinch).
