---
description: Drive an Apple TV simulator with its Siri Remote's buttons and a keyboard — move focus, select, go back, go home, play/pause. Use when testing a tvOS app's focus navigation from a script.
---

# Apple TV

An Apple TV simulator has no touchscreen. It is driven the way a person
drives one: the Siri Remote's buttons, and a keyboard paired to it. Its screen
streams and screenshots like any simulator's.
Every flag: [commands.md#baguette-press](../../commands.md#baguette-press).

## Quick start

```bash
baguette boot --udid <UDID>
baguette press --udid <UDID> --button down      # move focus
baguette press --udid <UDID> --button select    # open what's focused
baguette press --udid <UDID> --button back      # one level back
baguette press --udid <UDID> --button home      # the TV button
baguette key   --udid <UDID> --code ArrowRight  # the keyboard moves focus too
baguette type  --udid <UDID> --text "search"    # into a focused text field
```

## The remote's buttons

| Button | On the Siri Remote |
|---|---|
| `home` | TV — straight to the Home screen |
| `back` | Back (`XCUIRemote` calls it `.menu`) — one level back |
| `select` | Clicking the clickpad's centre |
| `up` · `down` · `left` · `right` | Clicking the clickpad's edges: the D-pad tvOS's focus engine moves by |
| `play-pause` | Play/Pause |

`--duration` holds a button, as on any device: a long `select` opens a
context menu where an app offers one.

The keyboard works as a Bluetooth keyboard does on an Apple TV: the arrow
keys move focus, `Enter` selects, `Escape` goes back.

## In `baguette serve`

The device page shows the TV's screen in DeviceKit's `tv` bezel, with the
Siri Remote beside it: click the clickpad's edges and centre, Back, TV and
Play/Pause, holding a button holds it. With the screen focused, the arrow
keys, `Enter` and `Escape` go to the keyboard paired to the TV.

## Wire

The same press goes over `baguette serve`'s WebSocket and `baguette input`'s
stdin; the envelopes are in [wire.md](../../wire.md):

```json
{ "type": "button", "button": "down" }
{ "type": "key", "code": "ArrowDown" }
```

## Gotchas

- **Nothing to touch.** `tap`, `swipe`, `pinch` and wheel scrolls are refused
  by name (`Apple TV … can't do touch`), and so is an iPhone's button
  (`can't do power`). An Apple TV lists `buttons`, `key` and `type` in
  `/devices.json`, not `touch`.
- **No swipes on the clickpad yet.** The remote's touch surface isn't driven;
  clicking its edges moves focus the same way.
- **App Switcher stays in the page's toolbar** for an Apple TV, which has
  none; pressing it is refused by name.
- **Xcode 27's Device Hub silences the keyboard.** Once it attaches, keys
  answer ok and land nowhere while the remote's buttons still work; `baguette
  heal --udid <UDID>` takes the input back (it restarts the TV's home screen)
  — see [device-hub](../device-hub/README.md).
- **No Siri**, as on every device: the button isn't offered.

## See also

- [design.md](design.md) — the tvOS HID targets, why an iPhone's input crashed it, and where each usage was measured
- [buttons](../buttons/README.md) · [keyboard](../keyboard/README.md)
