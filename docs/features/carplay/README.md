---
description: Show and drive CarPlay in the browser or with --display carplay. Physical iPhones can use Baguette as a native USB car with a bundled or custom accessory identity, or Apple’s CarPlay Simulator.
---

# CarPlay

A device's CarPlay shows next to the phone, on a **car**. What plays the car
depends on the device:

- **An iPhone simulator** — baguette plugs a CarPlay car into the simulator's
  TVOut screen and starts a CarPlay session. Xcode 27 ships no Simulator.app
  and no simulator CarPlay of its own; this needs neither.
- **An iPhone on a cable** — by default its car is Apple's **CarPlay Simulator**, which
  connects to the phone by itself. baguette streams the car's screen from its
  window — the car's screen and its controls — and taps it with the Mac's mouse.

Either way it's the CarPlay plane on the *same* udid, reached with
`?display=carplay` (or `--display carplay` on the CLI).

CLI: [`baguette screenshot`](../../commands.md#baguette-screenshot) and
[`baguette input`](../../commands.md#baguette-input) take `--display phone|carplay`.

## Quick start

In focus mode (`/devices/<udid>`), the **screens rail** on the right offers an
**CarPlay** slot ([companion screens](../companion-screens/README.md)).
On a simulator, press **Attach a CarPlay display**; on a cabled iPhone, choose
a receiver and **Connect**. The CarPlay screen opens in a pane after a few
seconds. Opening a CarPlay stream attaches one too. On an Xcode older than 27, baguette uses Simulator.app →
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

### An iPhone on a cable

1. Install **CarPlay Simulator** (Additional Tools for Xcode, from
   developer.apple.com/download).
2. Give the terminal running baguette **Screen Recording** (to show the car) and
   **Accessibility** (to tap it) in System Settings → Privacy & Security.
   When launched from Codex, grant these permissions to Codex, then restart Baguette.
3. Plug the iPhone in and **unlock it**, open its page, click the car button,
   choose **Apple CarPlay Simulator**, then **Connect**. Baguette launches
   the app and connects the car; the pane shows the phone's CarPlay — the whole
   CarPlay Simulator window, so the car's own controls work from the pane too.

```sh
baguette screenshot --udid <PHONE-UDID> --display carplay -o carplay.png
```

### Choose the car

Click the **car button on the right**, choose **Baguette · USB** or
**Apple CarPlay Simulator**, then **Connect**. The popover is available
while CarPlay is open too. Baguette · USB uses the identity bundled in the build;
leave **Custom identity folder** empty. A custom folder overrides it.
The choice is saved per iPhone and overrides the environment default.

### Baguette as the car (native USB receiver)

Install `libimobiledevice` (`brew install libimobiledevice`), connect the
selected iPhone with a data cable, unlock it, and allow its CarPlay prompt.
Choose **Baguette · USB → Connect** in the car popover. Builds provisioned with
an identity need no folder or environment setup.

For CLI use (the directory override is optional):

```sh
export BAGUETTE_CARPLAY_RECEIVER=native
# Optional: use your own identity.pk8 + certificate.p7b
# export BAGUETTE_CARPLAY_IDENTITY_DIR=/absolute/path/to/offline-mfi
baguette screenshot --udid <PHONE-UDID> --display carplay -o carplay.png
baguette serve
```

The page's CarPlay pane and `baguette input --display carplay` use this same
receiver. Baguette authenticates as the car, receives the phone's H.264 video,
and sends touch through the CarPlay session. The receiver binds to the
selected phone's USB network. Repeated device lookups share its car.

The initial native receiver supports USB, a 1280×720 display and one finger.
Audio and Bluetooth/Wi-Fi bootstrap are not implemented. The environment
setting supplies the initial default before a phone has a saved choice.
Source builds contain no identity unless provisioned at build time; see
[identity and packaging](identity.md).

## Workflows

### Tap a CarPlay map template's nav-bar button

`CPMapTemplate`'s nav-bar `CPBarButton`s sit in the top band of the car's screen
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
on a real car — it is the measured difference, not a measured cause. See
[touches](../touches/README.md) for the `edge` field.

## HTTP

`GET /devices/:udid/carplay-receiver` describes `receivers`, the selected
`receiver`, and `identityDirectory`. `POST` to the same path accepts
`{"receiver":"native","identityDirectory":"/absolute/path"}` or
`{"receiver":"simulator"}`. An empty `identityDirectory` selects the bundled
identity; omitting it keeps the current override. It saves the choice and disconnects the old car;
`carplay-display` then connects the selected one. Both route trees support it.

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

- **A cabled iPhone must be unlocked** while CarPlay connects; a locked one
  doesn't answer the car's connect button, and attaching says so. Another car
  holding the phone's CarPlay (a wireless one) blocks it the same way. CarPlay Simulator connects only as it
  launches, so attaching relaunches it when it has lost the phone. Its window
  may be titled either with the phone name or `CarPlay Simulator - <name>`;
  both are recognized, and another phone’s window is excluded.
- **CarPlay Simulator's window has to stay on screen** — covered is fine,
  minimised or on another Space is not — and it comes to the front for a moment
  on every tap. A phone's car takes one finger: pinches, buttons, keys and
  scrolls answer `{"ok":false}`.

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
- **Attaching replugs the car.** CarPlay reconnects to it; the first frame
  takes a few seconds. Only an iPhone simulator has a TVOut screen to attach
  a car to.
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
- [touches](../touches/README.md) — the `edge` field
