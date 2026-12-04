---
description: What baguette drives on an Apple Vision Pro simulator — its screen, Home, Device Hub's camera (Free Look, Pan, Orbit, Dolly), logs and apps — and what it refuses. Use when scripting a visionOS simulator or checking why a tap is refused.
---

# Vision Pro

A Vision Pro simulator streams, screenshots and records like any simulator,
its Home toggles the Home View, and its camera moves the way Device Hub's
Free Look, Pan, Orbit and Dolly do. Its UI answers gaze and pinch, not a
finger, so nothing is offered to touch yet.
Every flag: [press](../../commands.md#baguette-press) ·
[viewpoint](../../commands.md#baguette-viewpoint).

## Quick start

```bash
xcodebuild -downloadPlatform visionOS          # the runtime, once (~7.6 GB)
xcrun simctl create "Vision" com.apple.CoreSimulator.SimDeviceType.Apple-Vision-Pro-4K \
  com.apple.CoreSimulator.SimRuntime.xrOS-27-2
baguette boot --udid <UDID>
baguette screenshot --udid <UDID> --output home.png   # 3840×2160
baguette press --udid <UDID> --button home            # toggle the Home View
baguette viewpoint --udid <UDID> --yaw 30 --z 0.5     # turn 30° left, half a metre back
baguette viewpoint --udid <UDID>                      # back to the default view
baguette stream --udid <UDID> --format mjpeg > out.mjpeg
```

## What it can do

| Checked on visionOS 27.2 | Offered, not yet checked | Refused |
|---|---|---|
| `screenshot`, `stream`, `logs` | `record`, `install`, `launch`, `openurl` | `tap`, `swipe`, `pinch`, `pan` — `can't do touch`; wheel scrolls — `can't do scroll` |
| `press --button home`, `viewpoint`, the `viewpoint` gesture | `notify`, `location`, `status-bar`, … | an iPhone's buttons — `can't do power`; `key`, `type`, `orientation`, `shake`, `heal` |

`/devices.json` lists `buttons` and `viewpoint`, not `touch`, for a visionOS
simulator.

## Move the camera

On the device page (`baguette serve`), the toolbar's camera modes are
Device Hub's, one selected at a time: **Interact** (the default), **Free
look**, **Pan**, **Orbit** and **Dolly**. In a camera mode a drag across the
screen moves the camera and the wheel dollies; **Interact** hands the pointer
back. **Reset view** returns to the default view.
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

- **No gaze or pinch yet.** Device Hub's Interact aims a gaze ray from a
  clicked point; that aiming isn't solved, so nothing on screen can be
  selected yet.
- **baguette remembers its own camera, not Device Hub's.** The headset is
  sent whole poses and can't be asked for one, so a camera moved in Device
  Hub jumps back on baguette's next move. Restarting `serve` starts from the
  default view.
- **Drag speeds and Orbit's pivot are baguette's own**, not measured against
  Device Hub.
- **The page frames it in DeviceKit's `tv` bezel.** DeviceKit ships no
  headset bezel; the view inside is the headset's own 1920×1080-point display.
- **`describe-ui` fails** with `unknown interface orientation 0`.
- **Home is the Digital Crown's press**, sent the way Device Hub sends it.

## See also

- [design.md](design.md) — why an iPhone's Home crashed visionOS's backboardd, the camera's pose message, and what Device Hub sends for the rest
- [buttons](../buttons/README.md) · [apple-tv](../apple-tv/README.md)
