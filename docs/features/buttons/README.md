---
description: Press and hold a simulated device's buttons — its side buttons, a watch's crown, and the toolbar's Home, Lock and App Switcher. Use when a flow needs a side-button tap, a timed long-press, or a way home.
---

# Buttons

Press-and-release one of a device's buttons. Each device has its own: an
iPhone's side buttons, a watch's crown, Android's navigation bar. A press
names the button the way that device does.
Every flag: [commands.md#baguette-press](../../commands.md#baguette-press).

## Quick start

```bash
baguette press --udid <UDID> --button volume-up
baguette press --udid <UDID> --button action --duration 1.2   # long-press
baguette press --udid <UDID> --button app-switcher
```

In `baguette serve`, turn on `actionable` mode and each button drawn on the
bezel becomes a real button: click → tap; click and hold → a real long-press
(the page forwards the `mousedown` → `mouseup` time as `duration`). Home and
App Switcher are in the toolbar.

## Each device's buttons

A button is on the device's **body** (drawn on its bezel), on its
**remote**, or in the **toolbar** (one the device offers but doesn't draw).

| Device | On its body | In the toolbar |
|---|---|---|
| iPhone, iPad | `power` · `volume-up` · `volume-down` · `action` | `home` · `lock` · `software-keyboard` · `app-switcher` · `swipe-to-home` · `swipe-to-app-switcher` · `pull-down-to-lock-screen` · `pull-down-to-notification-center` |
| Apple Watch | `digital-crown` · `side-button` · `left-side-button` | the same as an iPhone |
| iPhone Duo | `power` · `volume-up` · `volume-down` · `action` | the same as an iPhone |
| Android | `power` · `volume-up` · `volume-down` | `home` · `back` · `app-switcher` · `lock` |
| Apple TV | its Siri Remote: `home` · `back` · `select` · `up` · `down` · `left` · `right` · `play-pause` — see [apple-tv](../apple-tv/README.md) | — |

What they do on iOS:

| Button | Effect |
|---|---|
| `home` | Home; on an iPhone with a home button, its bezel cap presses this too |
| `lock` | Sleep / wake |
| `power` | Sleep / wake (Face ID devices) |
| `volume-up` · `volume-down` | Volume |
| `action` | The action button's shortcut |
| `software-keyboard` | Toggle the on-screen keyboard; see [Keyboard](../keyboard/README.md#software-keyboard) |
| `app-switcher` | The multitasking cards: Home pressed twice ~150 ms apart, so it works on Face ID iPhones too |
| `swipe-to-home` · `swipe-to-app-switcher` | A swipe up from the home indicator — fast, or slow with a dwell |
| `pull-down-to-lock-screen` · `pull-down-to-notification-center` | A pull down from the top-left or top-right edge |

`GET /devices.json` shows which devices have buttons at all (the `buttons`
ability). A phone on a cable and a CarPlay screen have none.

## Hold duration

`duration` is seconds. `0` (or absent) → a ~100 ms tap; non-zero is the
down→up hold time, floored at 20 ms so a bogus `0.001` doesn't underrun the
simulator's HID dispatch. iOS tells a tap from a long-press for most side
buttons:

| Button | Short tap | Long hold (≥ ~0.8 s) |
|---|---|---|
| `action` | Fires the assigned shortcut | "Hold for Ring" / silent flip |
| `power` | Sleep / wake | Siri (≥ ~1.5 s) / Emergency SOS slider (≥ ~5 s) |
| `volume-up` · `volume-down` | Volume | Accessibility shortcut |

The swipes keep their own pace; a hold doesn't change them. The page measures
the hold for you; programmatic clients pass `duration` themselves.

## Wire

The same press goes over `baguette serve`'s WebSocket and `baguette input`'s
stdin; the envelope is in [wire.md](../../wire.md):

```json
{ "type": "button", "button": "action", "duration": 1.2 }
```

HID codes are never on the wire — the button's name is enough.

## Gotchas

- **A button the device doesn't have is refused by name**: `press --button
  digital-crown` on an iPhone answers `iPhone 17 Pro can't do digital-crown`
  and exits 1, and the wire answers `{"ok":false,"error":"… can't do …"}`.
- **`siri` is no device's button.** Every known Indigo path crashes
  `backboardd`.
- **Long holds block.** The press sleeps for its hold, so holds beyond ~5 s
  block the calling thread. Clients that need input during a hold should
  split it into `touch1` `down` / `up` events.
- **iPhone Duo's side buttons** ignore the simulator's usual press; baguette
  presses them the way Device Hub does — see [iphone-duo](../iphone-duo/README.md).
- **Xcode 27:** once Device Hub attaches, presses report ok and do nothing
  until healed — see [device-hub](../device-hub/README.md).

## See also

- [design.md](design.md) — the model, how each kind of button reaches the simulator, and where every number comes from
- [touches](../touches/README.md) · [keyboard](../keyboard/README.md) · [shake](../shake/README.md)
