---
description: The page's screens rail — open a device's CarPlay display and its paired Apple Watch next to the phone, and drive the watch. Use when testing a watch app, or to find the CarPlay pane.
---

# Companion screens

A simulator can drive more than its own glass. Two extra screens are worth
looking at next to the phone:

- **CarPlay** — a car baguette attaches to the *same* device: a second
  framebuffer plane on the same udid. Everything about it is in
  [carplay](../carplay/README.md).
- **Apple Watch** — not a plane at all. A paired watch is a device of its own,
  with its own udid, boot state and framebuffer, so it streams down the
  ordinary phone-display route against that udid.

## Quick start

In focus mode (`/devices/<udid>`) both screens are offered from the
**screens rail** on the right edge, above the plugins rail. Every screen keeps
a slot whether or not it is there:

| State | Slot | Click |
| --- | --- | --- |
| attached / booted | lit | opens the pane |
| paired watch, not booted | dimmed | **Boot** button, then opens the pane |
| not there | dimmed | how to attach one, plus **Check again** |

To get one:

- **CarPlay** — press **Attach a CarPlay display** ([carplay](../carplay/README.md)).
- **Apple Watch** — create a watch simulator in Xcode, then
  `xcrun simctl pair <watch-udid> <phone-udid>`.

The rail looks again whenever the page comes back to the foreground, and on
**Check again**. Which panes you had open is remembered; a remembered pane
whose screen has since gone away is skipped rather than opened onto a dead
socket.

The watch needs no flag on the CLI: it is its own udid, so the ordinary
commands point at it.

## Workflows

### Drive the watch

A watch pane has no bezel, so its two hardware buttons sit in a pill under it.
Both ride the ordinary `button` envelope ([wire.md](../../wire.md)) down the
watch's own socket as `digital-crown` / `side-button` / `left-side-button`.

| You want | Do this |
| --- | --- |
| tap something | click it |
| scroll a list | **drag** on the face |
| back to the watch face / app grid | **Crown** (press again for the grid) |
| Control Centre | **Side** |
| Siri, Wallet, power menu | not reachable — those are hold and double-press |

Verified against a real paired Series 11: tap launches an app, Crown walks
face → grid, Side opens Control Centre, drag scrolls Settings.

## HTTP

```
GET  /devices/:udid/companion-screens.json      what's attached   (or /simulators/:udid/…)
```

```json
{
  "external": { "available": true, "width": 800, "height": 480 },
  "watch": {
    "available": true,
    "udid": "…",
    "name": "Apple Watch Series 11 (46mm)",
    "state": "Booted"
  }
}
```

The key is `external`, not `carplay`, and it carries the bound display's size:
the plane binds *the best external display*, whether baguette attached the car
or something else lit the screen. `available` means a
framebuffer actually binds, not just that a screen is listed — the same check
the stream performs, so the rail and the stream can't disagree. Absence is an
answer, not an error; only an unknown udid is a failure (404). Both probes fail
closed. Browser-facing only: these routes are not plugin-reachable.

Attaching a car is `POST /devices/:udid/carplay-display` — see
[carplay](../carplay/README.md#http).

## Gotchas

- **Watch:** the crown presses but doesn't turn (rotation is a HID axis baguette
  doesn't drive) — drag on the face to scroll. The scroll wheel does nothing
  over a watch pane (it emits a two-finger pan, which watchOS ignores in a
  list). Only a plain press is sent: double-press (Wallet) and holds (Siri on
  the crown, power menu on the side button) aren't offered yet.
- **Nothing is pushed from the host.** Attaching a display raises no event the
  browser can see; the rail asks on page load, on focus, and on **Check again**.


## See also

- [design.md](design.md) — why the rail probes the way it does, its routes, pane layout, the watch's buttons
- [carplay](../carplay/README.md) · [touches](../touches/README.md) · [buttons](../buttons/README.md) · [iphone-duo](../iphone-duo/README.md)
