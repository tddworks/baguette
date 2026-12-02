---
description: How baguette drives an Apple Vision Pro simulator — why an iPhone's Home (0x33) kills visionOS's backboardd, Home on 0xC8 as Device Hub sends it, and the pose, manipulator and vhmdd surface not built yet.
---

# Vision Pro — design

## Status & scope

**Built** on Xcode 27.2 with the visionOS 27.2 runtime (24N120): the screen
(stream, screenshot, record), Home, and every non-input ability. **Not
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
(measured on visionOS 27.2).

A tap on `0x32` is safe but does nothing: the guest makes a trackpad service
for it, then removes it, and the app under the point never opens.

## Not built: what Device Hub sends for the rest

| Control | Device Hub sends |
|---|---|
| Interact (gaze and pinch) | `.manipulator`: pinching and touching per hand, a hand matrix, a gaze ray (`gazeFollowsMouse`, `mouseDownPinch`) |
| Free Look, Pan, Orbit, Dolly | `.camera`: a 4×4 camera matrix |
| Digital Crown turn | `IndigoHIDMessageForDigitalDialEvent(±1)` |
| Scenes, immersion, pose | XPC to the guest's `com.apple.vhmdd`: `request_environments`, `set_active_environment`, `change_immersion_level`, `get_pose`, `set_pose` |

Both pose kinds go through `IndigoHIDMessageForPalomaPose`, built inside the
plugin, under `kHIDUsage_AppleVendor_PalomaPose`. SimulatorKit doesn't export
it. visionOS's SimulatorHID
(`CoreSimulator.framework/…/Platforms/xros/…/SimulatorHID`) registers
`PalomaPoseService`, `ManipulatorService`, `SelectionStreamService`,
`MainScreenButtonsService`, `DigitalDialService` and `ExternalKeyboardService`.
Their targets, and the message's layout, are still to be read before
anything is sent there.
