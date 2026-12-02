---
description: What baguette drives on an Apple Vision Pro simulator today — its screen, Home, logs and apps — and what it refuses. Use when scripting a visionOS simulator or checking why a tap is refused.
---

# Vision Pro

A Vision Pro simulator streams, screenshots and records like any simulator,
and its Home toggles the Home View. Its UI answers gaze and pinch, not a
finger, so nothing is offered to touch yet.
Every flag: [commands.md#baguette-press](../../commands.md#baguette-press).

## Quick start

```bash
xcodebuild -downloadPlatform visionOS          # the runtime, once (~7.6 GB)
xcrun simctl create "Vision" com.apple.CoreSimulator.SimDeviceType.Apple-Vision-Pro-4K \
  com.apple.CoreSimulator.SimRuntime.xrOS-27-2
baguette boot --udid <UDID>
baguette screenshot --udid <UDID> --output home.png   # 3840×2160
baguette press --udid <UDID> --button home            # toggle the Home View
baguette stream --udid <UDID> --format mjpeg > out.mjpeg
```

## What it can do

| Checked on visionOS 27.2 | Offered, not yet checked | Refused |
|---|---|---|
| `screenshot`, `stream`, `logs` | `record`, `install`, `launch`, `openurl` | `tap`, `swipe`, `pinch`, `pan` — `can't do touch`; wheel scrolls — `can't do scroll` |
| `press --button home` | `notify`, `location`, `status-bar`, … | an iPhone's buttons — `can't do power`; `key`, `type`, `orientation`, `shake`, `heal` |

`/devices.json` lists `buttons`, not `touch`, for a visionOS simulator.

## Wire

```json
{ "type": "button", "button": "home" }
```

The envelope is in [wire.md](../../wire.md).

## Gotchas

- **No gaze or pinch yet.** Device Hub's Interact, Free Look, Pan, Orbit and
  Dolly use visionOS's own pose messages; baguette doesn't send them yet.
- **`describe-ui` fails** with `unknown interface orientation 0`.
- **Home is the Digital Crown's press**, sent the way Device Hub sends it.

## See also

- [design.md](design.md) — why an iPhone's Home crashed visionOS's backboardd, and what Device Hub sends for the rest
- [buttons](../buttons/README.md) · [apple-tv](../apple-tv/README.md)
