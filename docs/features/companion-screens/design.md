---
description: Why the companion-screens rail works the way it does — how it probes a device's CarPlay display and paired watch, why it is a rail and not a standing pane, its routes, and the watch's buttons. CarPlay itself is in carplay/design.md.
---

# Companion screens — design

The rail and its panes. What a CarPlay display is, how a simulator gets one
and how its touches land is [carplay](../carplay/design.md).

## Path

- Page rail → `GET /devices/:udid/companion-screens.json` → `CompanionScreens`
  (CarPlay probe = the stream's own `Display.resolve()`; watch = one phone's
  side of `simctl list pairs -j`). `POST …/carplay-display` →
  `ExternalDisplays.reattachCarPlay()` — see [carplay](../carplay/design.md).
- `?display=carplay` / `--display carplay` → `StreamDisplayPlan` → bind the
  best external framebuffer port.
- Gestures on the CarPlay plane → [carplay](../carplay/design.md#hid-targets--the-rule).
- The page's `families/simulator/internal/screens-rail.js` owns the rail and state card, not the streams —
  opening a pane calls back into `page/device-page.js`, which owns every
  `StreamSession` on the page.

## Why it is a rail and not a pane that's just there

The CarPlay pane used to mount on every page load. That was worse than
clutter: `?display=carplay` doesn't only *read* the CarPlay plane, it
asks the host to **attach one** (`ExternalDisplays.enableCarPlay()`,
which replugs a car and restarts CarPlay — [carplay](../carplay/design.md)). So opening
a device's tab to look at it changed the device.

Nothing is asked for now until you open a pane, and the rail only
offers a screen the host already reports as attached — so the enable
path is never reached by accident.

## The routes

`udidParam` reads the udid **positionally** — the second-to-last path
segment — so the attach route is `…/:udid/carplay-display` and not the
tidier-looking `…/:udid/companion-screens/carplay`. A route that buries
the udid deeper still compiles and still matches; it just answers
`unknown udid: companion-screens` forever. `Server.udid(inPath:)` is
that rule as a pure function, and the route paths are pinned against it
in `CompanionScreensRouteTests`.

The key is `external`, not `carplay`, and it carries the bound display's
size. `DisplayKind.carPlay` names the **plane** — the wire query stays
`?display=carplay` — but that plane binds *the best external display*,
whatever the I/O → External Displays menu attached. That menu offers
CarPlay alongside several plain resolutions, and they are not
interchangeable: on an iOS 27 beta runtime the plain resolutions attach
and stream while the CarPlay entry attaches nothing. Labelling the pane
"CarPlay" while it shows an 800×480 TVOut is a small lie, so the size
travels and the rail reports what it actually bound.

Absence is an answer, not an error — a device with neither is the
common case, so only an unknown udid is a failure (404). Both probes
fail closed: a CarPlay plane that won't bind reads as "no CarPlay", and
an unreadable pairing table reads as "no watch", because a rail that
can't say what's attached should offer nothing rather than offer a pane
that can't open.

## "Available" means bindable, not named

There are two different questions here and they give different answers:

| Question | Asked by | Answers "yes" when |
| --- | --- | --- |
| Is a CarPlay screen listed? | `ExternalDisplays.isCarPlayConnected` | Connected Screens names one |
| Can we stream it? | `Display.resolve()` | a framebuffer port actually binds |

A device can sit in the gap: **registered, with no framebuffer behind
it.** That happens when a display was enabled and its host window has
since gone — `simctl io <udid> enumerate` still lists the screen with
its size and type, but there is no `IOSurface port:` block under it, and
`simctl io <udid> screenshot --display <id>` fails with *"Timeout
waiting for screen surfaces"*. Apple's own tooling can't get a frame
either; it isn't a baguette problem.

The route asks the second question — the same `resolve()` the stream
performs — so the rail and the stream cannot disagree. Trusting the
first one is what produced the original symptom: a lit rail button
opening a pane that could never paint.

## When a stream can't bind anyway

The pane also handles being wrong. `streamWS` writes
`{"ok":false,"error":…}` on the socket and closes when `bind` throws,
and the pane renders that under the frame with the same instructions the
rail's card carries, plus the server's verbatim error
(`noMatchingFramebuffer(carPlay)`) to search for. That answer used to go to
`console.log` and nowhere else, which is what made the black rectangle
so confusing.

Browser-facing only. It reports what the host has attached to a device,
which is the sort of thing a plugin should have to declare a capability
for, and no capability covers it — so it rides the browser-trust check
alone and is not plugin-reachable.

## Watch buttons

Both buttons ride the ordinary `button` envelope down the watch's own socket — `DeviceButton` already carried
`digital-crown` / `side-button` / `left-side-button` on HID page 12, so
nothing new was needed on the wire.

## The rail re-probes when the page regains focus

Attaching a display happens in another application, and there is no
event for it. So the rail looks again whenever the page comes back to
the foreground, which is exactly the moment you return from
Simulator.app. Before this, an attached display "wasn't there" until a
full reload or a **Check again** press.

It only *acts* when the answer differs (`CompanionScreens.sameAs`).
`refresh()` closes and reopens panes, so re-rendering on an unchanged
probe would tear down and rebuild live streams every time you tabbed
back. Both `focus` and `visibilitychange` fire together in some
browsers, so an in-flight latch collapses them into one request.

## Layout

Both rails share one right-edge stack (`.right-rails`) so they can't
overlap. That container is deliberately centred with
`justify-content: center` on a full-height box rather than
`transform: translateY(-50%)`: a transformed element becomes the
containing block for `position: fixed` descendants, and the plugin
panel and its flyout are both fixed and mounted inside it.

How much of the window each pane gets is one set of variables on
`#simNativeView`, keyed off `data-companions` (a space-separated list
of the open panes) and the window width:

| | device | each companion |
| --- | --- | --- |
| nothing open | `96vw` | — |
| one pane | `46vw` | `42vw` |
| both panes | `30vw` | `29vw` |
| ≤ 960px (stacked) | `92vw` | `92vw` |

Below 960px the row becomes a column, so height becomes the contended
axis instead and the two share it 55 / 45 in the phone's favour.

## Known limits, and why

- **The crown presses but doesn't turn.** Rotation is a separate HID
  axis that baguette doesn't drive. **The scroll wheel does nothing over a
  watch pane:** `WheelGestureSource` emits a two-finger pan, which watchOS
  ignores in a list. Only a plain press is sent; the double-press (Wallet)
  and the holds (Siri on the crown, power menu on the side button) would need
  a `duration` and a repeat, which the buttons don't offer yet.
- **Nothing is pushed from the host.** The rail asks: on page load, on focus
  (`bindFocusReprobe`), and on **Check again**. Open panes are remembered in
  `localStorage` (`baguette.companionScreens`).
