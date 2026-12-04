---
description: What baguette drives on an Apple Vision Pro simulator — its screen, Home, taps and drags as gaze and pinch, Device Hub's camera (Free Look, Pan, Orbit, Dolly), logs and apps. Use when scripting a visionOS simulator.
---

# Vision Pro

A Vision Pro simulator streams, screenshots and records like any simulator,
its Home toggles the Home View, a tap or drag reaches its UI as the wearer
looking and pinching — as Device Hub's Interact does — and its camera moves
the way Device Hub's Free Look, Pan, Orbit and Dolly do.
Every flag: [tap](../../commands.md#baguette-tap) ·
[press](../../commands.md#baguette-press) ·
[viewpoint](../../commands.md#baguette-viewpoint).

## Quick start

```bash
xcodebuild -downloadPlatform visionOS          # the runtime, once (~7.6 GB)
xcrun simctl create "Vision" com.apple.CoreSimulator.SimDeviceType.Apple-Vision-Pro-4K \
  com.apple.CoreSimulator.SimRuntime.xrOS-27-2
baguette boot --udid <UDID>
baguette screenshot --udid <UDID> --output home.png   # 3840×2160
baguette press --udid <UDID> --button home            # toggle the Home View
baguette tap --udid <UDID> --x 960 --y 604 --width 1920 --height 1080   # look at Files, pinch
baguette viewpoint --udid <UDID> --yaw 30 --z 0.5     # turn 30° left, half a metre back
baguette viewpoint --udid <UDID>                      # back to the default view
baguette stream --udid <UDID> --format mjpeg > out.mjpeg
```

## What it can do

| Checked on visionOS 27.2 | Offered, not yet checked | Refused |
|---|---|---|
| `screenshot`, `stream`, `logs` | `record`, `install`, `launch`, `openurl` | `fingers` — `can't do hand`; wheel scrolls — `can't do scroll` |
| `press --button home`, `tap`, `swipe`, `pinch`, `pan`, `viewpoint` | `notify`, `location`, `status-bar`, … | an iPhone's buttons — `can't do power`; `key`, `type`, `orientation`, `shake`, `heal` |

`/devices.json` lists `buttons`, `viewpoint` and `touch` for a visionOS
simulator. Its view is 1920×1080 points.

## Touch it

A touch reaches the headset as the wearer looking at the point and
pinching: a **tap** opens what is under it; a **drag** pinches there and
moves the hand, so a list scrolls, and the bar under a window moves the
window;
**two fingers** pinch with both hands — spread them to zoom, move them
together to scroll. On the device page, **Interact** (the default mode)
does this with the pointer: click, drag, and Option-drag to pinch.

## Move the camera

On the device page (`baguette serve`), the toolbar's camera modes are
Device Hub's, one selected at a time: **Interact** (the default), **Free
look**, **Pan**, **Orbit** and **Dolly**. In a camera mode a drag across the
screen moves the camera; **Interact** hands the pointer back. In every mode
the trackpad moves the space as Device Hub's does: two fingers slide it,
a pinch moves into or out of it. **Reset view** returns to the default view.
Every mode grabs the world: what is under the pointer follows it.

From a script, `baguette viewpoint` puts the head at an absolute pose:
`--yaw` degrees left, `--pitch` degrees up (held within ±89°), and `--x`
right, `--y` up, `--z` back in metres from the default view. No flags is the
default view. To move on from where the head is, send drags on
`baguette input` or the stream socket:

```json
{ "type": "viewpoint", "move": "look", "dx": -120, "dy": 0, "width": 2732, "height": 2048 }
{ "type": "viewpoint", "move": "reset" }
{ "type": "button", "button": "home" }
```

The envelopes are in [wire.md](../../wire.md#viewpoint).

## Gotchas

- **Quit Device Hub, or keep its pointer off the headset**, while baguette
  touches it: Device Hub sends its own gaze whenever the mouse moves over its
  view, and that wins.
- **A tap on a window behind others only brings it forward**, as on the
  device; tap again to act on it.
- **baguette remembers its own camera, not Device Hub's.** The headset is
  sent whole poses and can't be asked for one, so a camera moved in Device
  Hub jumps back on baguette's next move. Restarting `serve` starts from the
  default view.
- **Drag speeds and Orbit's pivot are baguette's own**, not measured against
  Device Hub: a dragged hand moves 2.5 mm a point, and visionOS carries a
  window much further than the pointer went.
- **The aim is measured on the 3840×2160 Vision Pro** (focal length 0.505 of
  the width); the "at 2732×2048" model is unchecked.
- **The page frames it in DeviceKit's `tv` bezel.** DeviceKit ships no
  headset bezel; the view inside is the headset's own 1920×1080-point display.
- **`describe-ui` fails** with `unknown interface orientation 0`.
- **Home is the Digital Crown's press**, sent the way Device Hub sends it.

## See also

- [design.md](design.md) — why an iPhone's Home crashed visionOS's backboardd, the camera's pose message, and what Device Hub sends for the rest
- [buttons](../buttons/README.md) · [apple-tv](../apple-tv/README.md)
