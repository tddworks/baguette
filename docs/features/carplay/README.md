---
description: Attach a CarPlay car to an iPhone simulator — no Simulator.app, no real iPhone — then watch and drive it in the page's CarPlay pane or from the CLI with --display carplay. Use when testing a CarPlay scene or template.
---

# CarPlay

An iPhone simulator can show CarPlay next to the phone. baguette plugs a
CarPlay car into the simulator's TVOut screen and restarts CarPlay on it; the
car is a second framebuffer plane on the *same* udid, reached with
`?display=carplay` (or `--display carplay` on the CLI), with its own touch
digitizer. Xcode 27 ships no Simulator.app and no simulator CarPlay of its own;
this needs neither.

CLI: [`baguette screenshot`](../../commands.md#baguette-screenshot) and
[`baguette input`](../../commands.md#baguette-input) take `--display phone|carplay`.

## Quick start

In focus mode (`/devices/<udid>`), the **screens rail** on the right offers an
**External display** slot ([companion screens](../companion-screens/README.md)).
With no car attached it shows **Attach a CarPlay display**: press it, wait a few
seconds, and the CarPlay home screen opens in a pane. Opening a CarPlay stream
attaches one too. On an Xcode older than 27, baguette uses Simulator.app →
I/O → External Displays → CarPlay instead.

From a terminal:

```sh
# one frame from the CarPlay plane (enables the display first)
baguette screenshot --udid <UDID> --display carplay -o carplay.png

# gestures against the CarPlay digitizer, over the stdin pipe
baguette input --udid <UDID> --display carplay < gestures.jsonl

# require an already attached display, without opening Simulator menus
baguette input --udid <UDID> --display carplay --require-existing-display < gestures.jsonl
```

## Workflows

### Tap a CarPlay map template's nav-bar button

`CPMapTemplate`'s nav-bar `CPBarButton`s sit in the top band of the head unit
and can swallow a plain wire `tap` ([#75](https://github.com/tddworks/baguette/issues/75))
— the handler never fires and the app only sees the bar auto-hiding — while a
finger on the browser canvas at the same point presses the button. Everything
else on the plane (home-screen icons, the map itself, a presented
`CPListTemplate` / `CPGridTemplate` / `CPTripPreviewTemplate`) takes the
unflagged tap fine, which makes it look like wrong coordinates when it isn't.
Send the tap with the top-edge flag, which makes it byte-for-byte what the
browser sends:

```sh
printf '{"type":"tap","x":742,"y":44,"width":800,"height":480,"edge":"top"}\n' \
  | baguette input --udid <UDID> --display carplay
```

The bar auto-hides, so expect the first tap to wake it and a second ~700 ms
later to land. Whether the flag is what CarPlay keys on has not been confirmed
on a head unit — it is the measured difference, not a measured cause. See
[touches](../touches/README.md) for the `edge` field.

## HTTP

```
POST /devices/:udid/carplay-display             attach a car (again), answer what the rail can show
```

It answers the rail's own [`companion-screens.json`](../companion-screens/README.md#http)
shape, probed afresh — so it can say "attached, but nothing to stream yet"
rather than claiming success. Browser-facing only: not plugin-reachable.

For an already attached display, add `requireExistingDisplay=1` to the stream
WebSocket query. A missing display then fails the stream instead of attaching
one; any value other than a single `0` or `1` is rejected.

When a stream can't bind anyway, the socket gets `{"ok":false,"error":…}` and
closes; the pane shows the instructions plus the server's verbatim error
(`noMatchingFramebuffer(carPlay)`).

## Gotchas

- **Display enumeration respects `--device-set`.** The resolved custom
  directory is passed to `simctl`; an unavailable custom set does not select
  the default set. Enumeration waits up to 5 seconds for process exit and
  output, then requests termination and waits up to 1 more second. Throwing
  display resolution retains the exit status and diagnostic output on failure;
  availability probes keep their existing failure-handling behavior. On timeout
  or launch failure, output reads are cancelled and the pipe closes after
  pending I/O stops.
- **Blank is usually not baguette.** iOS does not mirror the phone onto an
  external display — an app has to put a scene or window on it — so a freshly
  attached plain-resolution display is black, in Simulator.app's window as
  much as in baguette's pane. CarPlay's dashboard is system UI and should
  appear on its own; a blank *CarPlay* display is a real runtime problem —
  see [design.md](design.md#why-an-external-display-is-usually-blank) for the
  log to check. If CarPlay is wedged, cold-boot the device rather than cycling
  the menu again.
- **Attaching restarts CarPlay.** It replugs the TVOut screen and relaunches
  the guest's CarPlay app, so it ends whatever CarPlay was showing; the first
  frame takes a few seconds. Only an iPhone simulator has a TVOut screen to
  attach a car to.
- **Older Xcodes: Simulator.app hosts the display.** Where baguette falls back
  to Simulator.app's menu, quitting Simulator.app tears the display down and
  the pane goes with it.
- **`--display` never falls back.** CarPlay with no framebuffer exits with
  `noMatchingFramebuffer(carPlay)` rather than showing the phone. An unrecognized value
  (`--display carply`) or an empty one (`--display "$PLANE"` with nothing in
  `$PLANE`) is a validation error, reported before the device is looked up.
  Omit the flag for the default.
- **Portrait externals are rejected.** The external plane must be landscape —
  strictly wider than tall, so a square surface is out too — and ≥ 50,000 px².
  There is no upper size bound — 1080p and 4K externals bind fine.
- **`POST /carplay-display` answers 500 with what failed** — no TVOut screen,
  a session CoreSimulator refused, or (older Xcodes) Simulator.app's menu
  failing, which needs Automation + Accessibility for whatever launched
  `baguette serve`.
- **CarPlay streams MJPEG regardless of the format picker.** H.264 starves on a
  mostly static screen without an IDR cadence the guest doesn't produce.

## See also

- [design.md](design.md) — how the car is attached on Xcode 27, its HID target and digitizer, why a real iPhone needs an Apple-issued accessory identity
- [companion-screens](../companion-screens/README.md) — the rail and the paired watch
- [head-unit](../head-unit/design.md) — real-iPhone CarPlay through Apple's CarPlay Simulator
- [touches](../touches/README.md) — the `edge` field
