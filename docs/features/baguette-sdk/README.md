---
description: The browser-side Baguette JS SDK — Baguette.use() and sim.mount() turn a simulator's definition.json into an interactive bezel, screen and buttons. Use when building a web page that drives a simulator served by baguette serve.
---

# Baguette JS SDK

The **browser-side library** behind every `baguette serve` page that drives a
simulator. A consumer page calls `Baguette.use(...)` and `sim.mount(...)`;
everything else — bezel, screen, buttons, pointer gestures, wire envelopes —
is internal. It is served by [`baguette serve`](../../commands.md#baguette-serve).

## Quick start — the entire public surface

```js
import { Baguette } from '/baguette/baguette.js';   // or window.Baguette

// "I want to use this iPhone simulator."
const sim = await Baguette.use({
  host: location.origin,      // baguette server origin
  udid: '...',                // simulator UDID
  send: (payload) => ws.send(JSON.stringify(payload)),  // wire sink
  log: (msg, isErr) => { ... },
});

// "Make it interactive."
sim.mount(document.getElementById('host'));

// Drive the model directly (advanced — same wire envelopes the
// gesture interpreter emits, type-safe, no JSON):
sim.screen.tap({ x: 100, y: 200 });
sim.screen.swipe({ from, to, duration: 0.25 });
sim.buttons[0].press({ hold: 1.5 });
sim.button('powerButton').press({ hold: 1.5 });    // by id

// Cleanup
sim.detach();
```

That's the whole consumer surface. No wire envelopes, no JSON shapes, no DOM
math, no `kind:` discriminators. Adding a new device family doesn't change one
line of the page code that calls this.

**The SDK never opens its own WebSocket.** The page owns the transport
lifecycle (it already needs the socket for frame streaming) and hands its
`send(payload)` callback to `Baguette.use`. What `send` receives is the gesture
wire documented in [wire.md](../../wire.md).

## How a page and the SDK talk

```
Consumer page                Baguette SDK                       Baguette server
─────────────────            ─────────────────                   ───────────────
                                                                /simulators/<udid>/definition.json
const sim = await    ──fetch──>                       ────GET───>     │
  Baguette.use({...})                                                  │
                              new Simulator(def, ...) <───JSON─────────┘
                                creates parts:
                                 • Screen
                                 • Button × N
                                 • Crown?, Keyboard?

sim.mount(container) ──────── Bezel.mount renders                ws://.../stream
                              Screen.bindDOM attaches            (page-owned WS)
                              PointerInterpreter                        ▲
                              Button.mount × N                          │
                                                                        │
user clicks power button ──── Button.press({hold: 1.5})                 │
                                ↓                                       │
                              transport.button(envelope, ...)           │
                                ↓                                       │
                              send({type:"button",button:"power", ──────┘
                                    duration: 1.5})
```

## HTTP — `GET /simulators/<UDID>/definition.json`

The SDK's first call: a per-simulator description of which parts the
simulator has, computed by Swift from the device's `chrome.json` plus
identity.

```json
{
  "identity": {
    "udid":  "1234-...",
    "name":  "iPhone 17 Pro",
    "model": "iPhone 17 Pro"
  },
  "screen": {
    "points":     { "width": 402, "height": 874 },
    "viewport":   { "width": 436, "height": 908 },
    "rect":       { "x": 18, "y": 18, "width": 400, "height": 872 },
    "clipRadius": 56,
    "bezelImage": {
      "rest": "/simulators/1234-.../bezel.png",
      "bare": "/simulators/1234-.../bezel.png?buttons=false"
    }
  },
  "buttons": [
    {
      "id":       "powerButton",
      "envelope": { "type": "button", "button": "power" },
      "images":   {
        "rest":    "/simulators/1234-.../chrome-button/powerButton.png",
        "pressed": "/simulators/1234-.../chrome-button/powerButton-down.png"
      },
      "z": "below"
    },
    { "id": "volumeUp", "envelope": {"type":"button","button":"volume-up"}, ... }
  ]
}
```

### Two units: points and bezel art

`screen.points` is the device's screen, in points: the units of every
gesture's coordinates and `width` / `height`. Everything else in `screen`
is the **bezel art's pixels**, for drawing only: `viewport` is the bare
bezel image and `rect` the hole in it the screen shows through. Use them as
ratios (`rect.x / viewport.width`), never as a size.

| Device | `points` | `rect` (art px) | Art scale |
|---|---|---|---|
| iPhone 17 Pro | 402×874 | 400×872 | ≈1× |
| Apple Watch Ultra 2 (49mm) | 205×251 | 205×251 | 1× |
| Apple Watch Series 10 (46mm) | 208×248 | 458×538 | ≈2.2× |

`points` is `null` when the device's model names no screen size; the SDK
then sizes gestures by `rect`, which is consistent with itself but not points.

Optional fields arrive on devices that have them:

- `"crown": { ... }` — Apple Watch's Digital Crown (rotary + click)
- `"keyboard": { ... }` — software keyboard input
- `"remote": { "buttons": [{ "id": "back", "envelope": {...} }, …] }` — a remote's
  buttons (an Apple TV's Siri Remote), in the order of the remote; the `Remote`
  part draws them beside the device

**No `kind:` tagged union.** Parts are member fields: the SDK constructs a
`Crown` part if `def.crown` is present, a `Keyboard` part if `def.keyboard` is
present, a `Remote` part if `def.remote` is present, otherwise skips. Watch's Digital Crown is its own class with
`rotate()` + `click()` — never confused with a press button.

## Gotchas

- **`rect` is not the screen's size.** Reading it as points makes Series 10
  (46mm) a 458×538 watch; take `screen.points`.
- **A borrowed bezel's `points` are that model's.** A phone framed in another
  model's chrome (`?chrome=`) reports the borrowed model's screen.

- **Apple Watch's crown isn't there yet.** Today's parts are bezel, screen,
  buttons, keyboard and remote.
- **Pages that have their own canvas** (the farm tile) don't call
  `Baguette.use`; they assemble the SDK's parts — transport, screen,
  keyboard — by hand.

## See also

- [design.md](design.md) — the device / parts / behaviours model and why it isn't data-driven UI
- [chrome-bezel](../chrome-bezel/README.md) — where the bezel and button images come from
- [wire.md](../../wire.md) — the envelopes `send` receives
