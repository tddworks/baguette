---
description: The buttons model — a device's ButtonLayout of Buttons that press themselves — and how each kind of button reaches SimulatorKit: HID usages from chrome.json, the legacy IndigoHIDMessageForButton codes, the real IndigoHIDMessageForHIDArbitrary signature.
---

# Buttons — design

## Status & scope

**Built** for iOS, iPadOS, watchOS, visionOS and tvOS simulators, iPhone Duo,
and Android emulators.

| For | Read |
|---|---|
| using it: names, holds, the wire | [README](README.md) |
| the keyboard (keys, `type`, the software keyboard's own behaviour) | [keyboard](../keyboard/design.md) |
| touches, including the edge strokes' digitizer recipe | [touches](../touches/design.md) |
| an Apple TV's remote: its targets and measured usages | [apple-tv](../apple-tv/design.md) |
| iPhone Duo's keys through Device Hub's service | [iphone-duo](../iphone-duo/design.md) |
| a HID target and why an unregistered one kills `backboardd` | [carplay](../carplay/design.md) |

## Ubiquitous language

| Term | Meaning | Not to be confused with |
|---|---|---|
| **button** | a control the user presses, named the way the device names it (`power`, `digital-crown`, `app-switcher`) | a HID usage — that's what some buttons send |
| **placement** | where the user finds a button: on the device's **body** (drawn on its bezel), on its **remote**, or in the page's **toolbar** | the button's position on the bezel, which is the chrome's |
| **button layout** | one device's buttons, in the order it lays them out — the only ones a press can name | the chrome's buttons, which may include ones the device can't press (an old iPhone's ring/silent switch) |
| **press** | the user pressing one button and holding it | `Press`'s older sense, a role that pressed `DeviceButton`s (gone) |
| **hold** | how long a press is held: no duration is a 100 ms tap; anything shorter than 20 ms is held 20 ms | a long press, which is just a long hold |

## The model, from the root down

```
Device
└── abilities.buttons → ButtonLayout ◇      THE DEVICE'S BUTTONS — button(named:); the page draws
    │                                       its body buttons' chrome caps, and only those
    └── Button ◆                            ONE CONTROL — name · placement · press(holding: Hold);
                                            it presses itself, each kind its own way:
        Simulator family:
        ├── HIDButton                       a body button: its HID usage (ButtonUsage ◇, per
        │                                   platform, from chrome.json), down · hold · up, on the
        │                                   surface's touch target
        ├── IndigoButton                    home, lock, software-keyboard: the simulator's own
        │                                   button message (IndigoHIDMessageForButton)
        ├── DoublePress                     app-switcher: presses home twice, 150 ms apart
        ├── EdgeSwipe                       swipe-to-home, swipe-to-app-switcher, the pull-downs:
        │                                   an edge-flagged drag (EdgeStroke ◇)
        ├── DeviceHubButton                 iPhone Duo's body buttons and lock: its usage through the
        │                                   guest's buttons service (DeviceKeys), as Device Hub does
        └── RemoteButton                    an Apple TV's Siri Remote: its consumer usage on the
                                            remote service, target 21 (SiriRemote ◇ lays them out)
        Android family:
        └── KeyEventButton                  its key code through `adb shell input keyevent`

Press ◇   the user's act: a button's name and a Hold — parsed from the wire, refused by name
          when the layout has no such button, else told to that button
Hold ◇    a press's hold, in seconds → microseconds
```

A simulator's buttons are laid out by its screen's input (`IndigoHIDInput`,
or `FoldableInput` on a foldable), so a press rides the same warmed HID
connection as the screen's touches and keys.

## The tells

```swift
// Press (the wire's act): find the button the user named, press it
layout.button(named: button)?.press(holding: hold)

// A button presses itself
HIDButton.press:       input.press(usage, named: name, holding: hold)
IndigoButton.press:    input.pressButtonMessage(code, named: name, holding: hold)
DoublePress.press:     of.press(holding: hold) · pause 150 ms · of.press(holding: hold)
EdgeSwipe.press:       input.swipe(stroke)
DeviceHubButton.press: keys.press(usage, holding: [], hold: hold or 0.25 s)
KeyEventButton.press:  keys.keyEvent(code, held: hold > 0)

// The page: draw the chrome caps the device lays out
chrome.buttons.filter { layout.button(named: $0.name) != nil }
```

## Invariants — each law, one owner

| Law | Owner |
|---|---|
| A device presses only the buttons it lays out; any other name is refused by name, never dropped | `ButtonLayout.button(named:)`, asked by `Press.missing(from:)` |
| A cap is drawn on the bezel only when the device lays out a button by that name | `SimulatorDefinition.compose(…, buttons:)` |
| No duration is a 100 ms tap; a hold is at least 20 ms | `Hold.microseconds` |
| A press that went down is released, whether or not the down's delivery is known | `IndigoHIDInput.press(_:down:up:holdUs:)` |
| What a body button sends is the usage Apple's chrome declares for it | `ButtonUsage` |
| Which body buttons a simulator has is its platform's | `ButtonUsage.onBody(of:)` |
| `siri` is no device's button: every known path crashes `backboardd` | every layout (left out on purpose) |

## The path

`baguette press`, the `button` envelope on `baguette input` / the stream
WebSocket, and the page's bezel caps and toolbar → `Press` → the device's
`buttons` ability (`ButtonLayout`) → `button(named:)` → that button's
`press(holding:)` → one of the irreducible SimulatorKit calls below, each sent
with `SimDeviceLegacyHIDClient.send`.

| Button kind | Buttons | SimulatorKit call |
|---|---|---|
| `HIDButton` | `power`, `volume-up`, `volume-down`, `action`; a watch's `digital-crown`, `side-button`, `left-side-button` | `IndigoHIDMessageForHIDArbitrary` |
| `IndigoButton` | `home`, `lock`, `software-keyboard` | `IndigoHIDMessageForButton` |
| `DoublePress` | `app-switcher` | `IndigoHIDMessageForButton` × 2 |
| `EdgeSwipe` | `swipe-to-home`, `swipe-to-app-switcher`, `pull-down-to-lock-screen`, `pull-down-to-notification-center` | the digitizer touch path ([touches](../touches/design.md)) |

## `IndigoButton` → `IndigoHIDMessageForButton`

Three-arg C function: `(buttonCode, operation, target)`. Codes are
hard-coded to what works on iOS 26.4:

```
home              → (0x0,  op, 0x33)
lock              → (0x1,  op, 0x33)
software-keyboard → (1008, op, 0x33)
```

`op` is `1` for down, `2` for up — `0` crashes `backboardd`. The `0x33` is the
digitizer routing target. This recipe has been stable through our test
surface; don't generalize it without isolating each button on a fresh sim.

`IndigoHIDMessageForButton` is pure C and thread-safe — useful as a sanity
check when input fails (unlike the mouse path, it doesn't need `MainActor`).

### `software-keyboard` — button 1008

Xcode 27.1's SimulatorHID maps button `1008` (`0x3f0`) to a keyboard event on
HID consumer page `12`, usage `184` (`0xb8`). The SDK's `IOHIDUsageTables.h`
names that usage `kHIDUsage_Csmr_Eject`. The mapping was inspected in
`IOHIDEventFromIndigoHIDData`: the branch at image offset `0x67e4` selects the
page and usage, then reaches `IOHIDEventCreateKeyboardEvent` at `0x6aa8`. The
host function copies its three arguments into the message without translating
the button code.

It toggles the software keyboard. Hardware-keyboard attachment is a separate
setting, exposed by CoreSimulator's `setHardwareKeyboardEnabled:keyboardType:error:`
selector; the toggle does not change it or answer whether the keyboard shows.

## `DoublePress` — the app switcher

Two consecutive `home` presses ~150 ms apart. SpringBoard listens to that
event source independently of whether the device has home-button hardware,
so the recipe is rotation-agnostic and works across the iPhone X+ family
(idb's `FBSimulatorPurpleHID` app-switcher path). A first press that fails is
not followed by a second.

## `HIDButton` → `IndigoHIDMessageForHIDArbitrary`

Four-arg C function. The signature is **not** what some open-source loaders
advertise. After reverse-engineering kittyfarm's typedef and matching it
against `nm` output of Xcode 26's `SimulatorKit`:

```c
IndigoHIDMessage* IndigoHIDMessageForHIDArbitrary(
    uint32_t target,    // 0x32 — same digitizer target the mouse path uses
    uint32_t page,      // HID usage page
    uint32_t usage,     // HID usage code
    uint32_t operation  // 1 down / 2 up
);
```

There is **no timestamp argument**. The `KeyboardArbitrary` variant some
loaders use is for HID page 7 (keyboard usages) only; the side buttons live on
pages 11 (telephony) and 12 (consumer), so they need the generic
`HIDArbitrary` symbol. Down, sleep for the hold, up — the same shape as the
legacy path.

### Where the usages come from

DeviceKit's `chrome.json` declares `usagePage` / `usage` beside each button's
image. Read across all 31 chrome bundles Xcode 27.2 installs:

| Button | Page | Usage | Chromes |
|---|---|---|---|
| `power` | 12 | 0x30 | 21 phones and tablets |
| `volume-up` / `volume-down` | 12 | 0xE9 / 0xEA | 21 |
| `action` | 11 | 45 | 5 |
| `home` | 12 | 64 | `phone`, `tablet` |
| `mute` | 11 | 46 | 8 older phones |
| `digital-crown` | 12 | 64 | 9 watches |
| `side-button` | 12 | 149 | 9 watches |
| `left-side-button` | 0xFF01 | 512 | `watch4`, `watch6` |

`lock` is in none of them; `tv` declares no buttons. Every bundle that draws a
button agrees on its usage, so `ButtonUsage` holds one table per platform
rather than reading chrome at press time — chrome is read for the page's caps
only. `home` is pressed with the legacy message (`IndigoButton`), not its
chrome usage; `mute` is drawn by no layout yet, so its cap isn't drawn.

## `DeviceHubButton` — iPhone Duo

On iPhone Duo the legacy press reaches `backboardd` but on a touchscreen
service, which SpringBoard ignores; Device Hub's own `mainScreenButtons`
service is what it listens to. Duo's body buttons and `lock` go through the
guest's `HIDButtons` program (`DeviceKeys`) with the keys Device Hub sends,
held a quarter second by default: `power` and `lock` both 12/0x30,
`volume-up` / `volume-down` 12/0xE9 / 0xEA, and `action` Apple's vendor
keyboard 0xFF00/0x66 — not the chrome's telephony usage. Its other toolbar
buttons are the lit panel's. Research: [iphone-duo](../iphone-duo/design.md).

## Browser overlay

The page positions each cap over the bare bezel from the pre-computed `box`
percentages `/devices/<UDID>/definition.json` ships, and forwards `mouseup` as
a `{type:"button", button:<name>}` envelope with the real
`mousedown→mouseup` hold time. No HID codes, no chrome lookups, no geometry
math on the client. A cap is in the definition only when the device lays out a
button by its chrome name, so a phone on a cable that borrows a chrome draws
none.

## Known limits

- **`siri`** — crashes `backboardd` via every known Indigo path (iOS 26.4);
  no layout has it. Don't add one until there is a tested recipe.
- **Holds beyond ~5 s** — the press sleeps for its hold on the calling
  thread. Streaming clients should split very long holds into `touch1`
  `down` / `up` events.

## Open questions

- Should `mute` (11/46, older iPhones' ring/silent switch) be laid out? The
  usage is on page 11 like `action`, which works; untested on a simulator.
- ~~Should a name that is both a system action and a drawn button (`home`) be
  two concepts?~~ No: the user presses one button. A device lays out `home`
  once, and that button knows how it gets home (an `IndigoButton` on iOS, a
  key code on Android).
- ~~Do we need a `Press` role beside the buttons?~~ No: a button presses
  itself; a role that pressed buttons by name was asking, not telling.
