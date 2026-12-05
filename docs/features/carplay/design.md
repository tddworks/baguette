---
description: How a simulator gets a CarPlay car without Simulator.app on Xcode 27, how a cabled iPhone's CarPlay reaches the page through Apple's CarPlay Simulator, why the car is the TVOut screen and a plist decides it, the guest patch, CarPlay's HID target and digitizer, why a real iPhone needs an Apple-issued accessory identity, and the dead ends.
---

# CarPlay — design

The [rail](../companion-screens/design.md) shows a CarPlay pane; this is
what's behind it. Code: `Sources/Devices/Simulator/CarPlay/`, the guest
patch in `Injected/CarPlaySupport/`.


## The domain: one CarPlay, family-specific cars

A device's **CarPlay** is one ability, `carPlay` → `CarPlay`: `isAttached`,
`attach()`, `reattach()`, and `display` — the car's screen and touch, the
`carPlay` plane `?display=carplay` streams. CarPlay is shown on a **car**,
and only what plays the car differs by family:

```
CarPlay ◆ (Device/Abilities/CarPlay)        isAttached · attach() · reattach() · display: Display
├── Simulator/CarPlay — SimulatorCarPlay     the car is the TVOut screen: TVOutCar ◇,
│                                            TVOutCarAttachment ◆ (the order), CarConnection ◆ (the calls)
└── iPhone/CarPlay    — PhoneCarPlay          Apple's CarPlay Simulator window and its mouse
                     — ReceiverCarPlay       Baguette's native car: ReceivingCar ◆, NativeCarReceiver
```

The wire, the CLI and the page don't know which: `--display carplay`,
`POST …/carplay-display` and the rail's CarPlay slot work wherever a device
registers `carPlay`. The laws `CaptureSource` keeps — fail closed, never
stream the phone, never attach when told not to — are written once, against
`CarPlay`.
## HID targets — the rule

**A HID target is only ever a constant some create-service message registered —
never a computed number.** `SimHIDVirtualServiceManager` keeps registered
services in a dictionary and **throws** on an unknown target, killing
`backboardd` and SpringBoard with it (it presents as the simulator
spontaneously rebooting). The guest names the valid set when it dies:
`(50, 13, 11, 53, 51, 302, 300, 1, 14, 60, 12, 100, 54, 1073741825, 301)` —
`50` = `0x32` phone, `53` = `0x35` pointer, `54` = `0x36` mouse, and the plain
`1` is CarPlay. `IndigoHIDTargetForScreen` is a trap (below). `0x32` is not a
digitizer but a **slot** filled for a built-in panel — last created wins —
which is why `IndigoHIDTouchTarget.panel(screenId:)` exists and is fed only
screen ids Connected Screens lists as Integrated. Only targets in that
published list are ever valid, which is what the `BAGUETTE_CARPLAY_TARGET`
probe override will accept (decimal or `0x`-prefixed; anything else is
ignored and the known-good constant is used). The override exists because
finding the right target is a search: the guest publishes the registered set
only when it rejects one, and rebuilding between candidates is far slower than
restarting with a different number.

## The external digitizer has to be built before it can be touched

Gestures on an external display used to restart the guest, reproducibly,
on a freshly created simulator. Two things were wrong at once, and this
is the half that had to be fixed first: **the digitizer being addressed
had never been built.** (The other half — the target itself — is
[below](#the-target-is-a-constant-not-a-computation).)

`IndigoHIDInput.warmServices` already created the pointer and mouse
services on every HID client; the CarPlay one was simply missing. So
touches were dispatched at a service that did not exist, and `backboardd`
died — SpringBoard and the CarPlay session with it.

### The recipe

SimulatorKit exports three service constructors, all producing the same
192-byte message and differing in two fields:

| Symbol | opcode `[0x30]` | `[0x40]` | `[0x44]` | args |
| --- | --- | --- | --- | --- |
| `IndigoHIDMessageToCreatePointerService` | 3 | `0x35` | — | none |
| `IndigoHIDMessageToCreateMouseService` | 5 | `0x36` | — | none |
| `IndigoHIDMessageToCreateCarPlayService` | 7 | 1 | flag | **1 byte** |
| `IndigoHIDMessageToRemoveCarPlayService` | 8 | — | — | none |

Common header: `calloc(1, 0xc0)`, `[0x18] = 0xa0`, `[0x1c] = 1`,
`[0x20] = 0x7fff0001`. Note `0x35` / `0x36` sit beside
`IndigoHIDTouchTarget.phone = 0x32` — these are routing targets, and each
must be **created before anything is sent to it**.

**The byte is `hasTouchScreen`**, not a screen index. Disassembling
Simulator.app's own call site names it:

```objc
id   config   = [self starkConfig];          // "Stark" — Apple's codename for CarPlay
BOOL hasTouch = [config hasTouchScreen];
msg = IndigoHIDMessageToCreateCarPlayService(hasTouch);
[self sendIndigoHIDData:msg];
```

baguette passes `true`: nothing reaches that path without wanting touch.
A knob-driven car would pass `false`.

`deinit` removes the service, so a display that goes away doesn't leave a
digitizer behind for the next session to inherit.

### The target is a constant, not a computation

Creating the service was necessary and not sufficient. The guest names
the real problem as it dies:

```
*** Terminating app due to uncaught exception 'NSInternalInconsistencyException',
reason: 'Encountered HID event with unexpected target 1073741826
         not in known targets: ( 50, 13, 11, 53, 51, 302, 300, 1, 14, 60, 12, 100, 54,
                                 1073741825, 301 )'
```

`SimHIDVirtualServiceManager` keeps registered services in a dictionary
and throws on anything else — which kills `backboardd` and SpringBoard
with it. Read the list: `50` is `0x32` (phone), `53` is `0x35`
(pointer), `54` is `0x36` (mouse), and the plain `1` sitting quietly in
the middle is the CarPlay service, registered moments earlier. Every
entry is a service something explicitly created.

baguette sent `1073741826` = `0x40000002`. That is
`IndigoHIDTargetForScreen(2)`, dutifully derived from the connected
screen id.

**`IndigoHIDTargetForScreen` is a trap.** It is a genuine SimulatorKit
export, it takes exactly the argument you have, and it returns
`0x40000000 | screenId` — a number that looks like a target and that no
service has registered. CarPlay's real target is a fixed plain `1`,
because the create message hardcodes `1` into its target slot at
`[0x40]` and the guest keys its registry on that raw value, unshifted
and unflagged — exactly as the pointer and mouse constructors hardcode
`0x35` and `0x36`. One service, one target, however many screens are
attached.

The other entry in that list worth naming is `1073741825`
(`0x40000001`): `1` wearing the `0x40000000` flag invented to match
`IndigoHIDTargetForScreen`. Something else registers it, so it never
crashed anything — it just delivered CarPlay's touches to the phone,
which is the harder failure to spot.

That "something else" has since been read out of `SimulatorHID`:
`createDigitizerForTargetID:withDisplayUID:isBuiltIn:` registers every
Integrated screen's `ScreenTouchService` under `0x40000000 | screenId`
— the mask bit is what the create message must carry — and `0x32` is a
second slot the same call fills for a *built-in* panel, last one
created wins. So `0x40000001` is the phone panel's own registration,
which is exactly why CarPlay's taps ended up on the phone. The
distinction only bites on a foldable, where two panels fight over the
slot; see [iphone-duo](../iphone-duo/README.md).

So `DisplayTouchTarget` addresses a registration for both planes and
computes nothing from a screen that is not Integrated. And
`warmServices` fails closed: if the CarPlay service cannot be created,
`ensureWarm` returns no client and every gesture is dropped, because
dispatching to an unregistered target is not a degraded mode — it is a
dead simulator.

### Why the target is resolved once

An earlier fix re-derived the target on every gesture, to stop a session
dispatching to a screen that had gone away. It is gone: a target is a
constant naming a registered service, so nothing about it can go stale,
and re-deriving it put a `simctl io enumerate` subprocess plus a
SimulatorKit port walk in front of every touch — including every move of
a drag. That is where "input is uber laggy" came from.

Dispatching to a display that has since detached is harmless now: the
service is still registered, so the event goes nowhere rather than
throwing. Only *unregistered* targets kill the guest, and a constant
cannot produce one.

The **watch** pane was never affected — a watch is a device of its own,
streamed on its own udid down the ordinary integrated digitizer path.

## What was actually wrong, in order

Three attempts missed before the fourth landed. Each failure narrowed it,
and each wrong answer is worth keeping because each one looked right.

| Target sent | Where it came from | What happened |
| --- | --- | --- |
| `0x40000002` | `IndigoHIDTargetForScreen(screenId)` | unregistered → guest throws → guest restarts |
| `0x40000001` | `1` plus an invented `0x40000000` flag | the phone panel's own digitizer (screen 1 under the mask bit) → CarPlay's taps drove the phone |
| **`1`** | what the create message actually registers | works |

Along the way two real bugs were fixed that were not this bug: a session
held one digitizer target for its whole life, and three fallbacks turned
"we don't know" into confident wrong answers — `?? cachedBinding()`,
`?? 0` for the screen id, and worst, `?? IndigoHIDTouchTarget.phone`,
which redirected an external plane's gestures onto the phone.

The lesson worth carrying: **`IndigoHIDTargetForScreen` is a trap.** It
is a real SimulatorKit export, it takes exactly the argument you have,
and it returns a plausible number that no service has registered.


## The map template's nav bar and the edge flag

The wire `tap` and the browser differed by one thing. The browser's touch source
classifies a point at `y / height ≤ 0.15` as the top band and
streams `touch1-*` with `edge: "top"`; `tap` had no way to carry
that hint, so its message went out with the edge bytes zeroed. It
can carry it now:

```sh
printf '{"type":"tap","x":742,"y":44,"width":800,"height":480,"edge":"top"}\n' \
  | baguette input --udid <UDID> --display carplay
```

That makes the wire `tap` byte-for-byte what the browser sent. Whether
the flag is what CarPlay keys on has not been confirmed on a head
unit — it is the measured difference, not a measured cause. The bar
auto-hides, so expect the first tap to wake it and a second ~700 ms
later to land, as it did in the browser. If a plain mouse click on
the same button in the web UI *also* works, the flag is not the
explanation: the mouse source's band is `0.07`, so that click ships
an unflagged `tap`.

## Before Xcode 27, Simulator.app hosts the display

On a CoreSimulator without `enableCarPlay:error:`, where baguette falls
back to Simulator.app's menu, an external display exists for as long as
**Simulator.app's window for it** does. Quit Simulator.app and the guest tears the display down —
`Discarding pending display`, `Invalidating screen controller: (null)` —
and the pane goes with it. baguette attaches to the framebuffer; it does
not host the screen and cannot keep one alive.

This is worth knowing because it explains a whole class of confusion:
a device whose Connected Screens still lists a CarPlay screen with no
`IOSurface` behind it is one whose host window has gone. Everything
downstream — the black pane, `simctl screenshot` timing out on the
screen, the rail reporting nothing attached — follows from that.

## Why an external display is usually blank

This is the confusing part, and it is mostly **not** baguette.

An external display in the iOS simulator shows nothing until something
on the device draws to it. iOS does not mirror the phone onto it — an
app has to put a scene or window on the external screen. So the default
state of a freshly attached plain-resolution display is black, in
Simulator.app's own window as much as in baguette's pane. If the window
is blank in Simulator.app, there is no framebuffer, and there is nothing
for any streamer to carry.

CarPlay is the exception worth separating out: its dashboard is system
UI and should appear on its own. A blank *CarPlay* display is therefore
a real runtime problem rather than a missing app — and the guest says so
plainly if you ask it:

```
xcrun simctl spawn <udid> log show --last 20m --style compact \
  --predicate 'category == "Session" AND subsystem == "com.apple.CarPlayApp"'
```

On a wedged device that reads:

```
didConnectIdentity:Car[2-21], is car display: YES
Session not yet available
willDisconnectIdentity:Car[2-21]
Discarding pending display: … CADisplay.name = TVOut; pixelSize = {800, 480}
Invalidating screen controller: (null)
```

The display attaches and CarPlay recognises it as a car display, but no
CarPlay **session** comes up, so the screen controller stays `(null)`,
nothing is ever drawn, and the display is dropped a minute or two later.
Black is the honest output of that: baguette is faithfully streaming a
framebuffer nobody rendered to.

Two things that log also settles:

- The CarPlay display is backed by `PurpleTVOut` — the CarPlay entry and
  the plain resolutions are the same TVOut plane wearing different
  identities. The plain ones connect as `AirPlay[…], is car display: NO`,
  which is why they attach reliably and stay blank; the CarPlay one
  connects as `is car display: YES` and needs the session.
- Repeated Disabled → CarPlay cycling is not free. Each attach changes
  the display's seed and modes, and a reconfiguration mid-setup is
  exactly what "Discarding pending display" is reporting. If CarPlay is
  wedged, cold-boot the device rather than cycling the menu again.

That also explains the intermittency. A framebuffer port only carries a
surface while something is compositing to it, and
`SimulatorKitFramebuffers.sizedFramebuffers` drops any port it can't size —
in practice, any port with no live surface, because `FramebufferDefaultSize`
reads its fallback keys off the port while the enumerate output shows
them alongside the descriptor's surface. So the set of ports the binder
sees changes from moment to moment: catch it while something has just
painted and the bind succeeds; ask a second later and the plane reports
nothing attached.

Deliberately not "fixed" by making surfaceless ports bind: that would
trade a clear "nothing attached" for a black rectangle, which is the
symptom this whole feature exists to stop showing you.

## Xcode 27: attaching CarPlay without Simulator.app

Found by experiment 2026-10-01 (Xcode 27.0) and 2026-11-29 (Xcode 27.2,
iOS 27.2, iPhone 18 Pro Max), where it was shipped. Nothing in it needs an
entitlement, Device Hub or a real iPhone.

### Why the menu can't work

Xcode 27 ships **DeviceHub.app instead of Simulator.app**
(`Xcode.app/Contents/Applications/DeviceHub.app`, bundle
`com.apple.dt.Devices`), and Device Hub has no I/O → External Displays.
Scripting `application "Simulator"` fails with `Can't get application
"Simulator" (-1728)` — not a permission problem, so no Automation grant
fixes it. Device Hub's only CarPlay is
`DeviceKit.framework/PlugIns/CarPlaySimulator.devicekitplugin`, Apple's
CarPlay Simulator for **real iPhones**: it links MobileDevice, CoreDevice,
MobileBluetooth and iAP2MessageKit and no CoreSimulator; on a simulator the
menu item is greyed out and the plug-in says `CarPlay requires a physical
iPhone.` (27.0, 27.1 beta, 27.2 alike). That route is
[a real iPhone](#a-real-iphone-apples-carplay-simulator-is-the-car).

### How the guest decides it has a car

Three facts, each found in the guest:

1. **The car is the TVOut screen.** Every iPhone profile declares screen 2
   `TVOut` (`external-0`) and screen 3 `Wireless` (typed `CarPlay`), both
   pre-created and powered off. Screen 3 always connects as
   `AirPlay[3-n], is car display: NO`. Simulator.app's CarPlay entry, too,
   produced `Car[2-n]`: display 2.
2. **A file decides car vs TV out, when TVOut is plugged in.** backboardd's
   `availableModesDidChangeForPurpleTVOut` (iOS 27.2
   `usr/libexec/backboardd`) reads the plist named by its environment
   variable `SIMULATOR_EXTENDED_DISPLAY_PROPERTIES` — every simulator
   process gets `<device>/data/Library/Application Support/Simulator/extended_display.plist`.
   With `stark = true` it logs `Making display 'PurpleTVOut' a car display
   for the simulator` and tags TVOut `(car)`; without the file, `a tvOut
   display`, then `(debounce | AirPlay)`. Nothing creates the file. It is
   read on the hotplug, so a TVOut already on must be replugged — and again
   by carkitd, which builds the session's screen from it about three
   seconds after the session starts. Removed before that, CarPlay sits at
   `Session not yet available` on a black car. **Left in place, it breaks
   the next boot**: a carkitd that starts while the file exists loops once a
   car is attached (~800 session updates a second, then a crash). So it is
   written for the attach and withdrawn once the dashboard shows.
   `{stark, hasTouchScreen, width, height}` with the screen's declared
   720×480 is enough.
3. **CarPlay's session comes from CoreSimulator.**
   `-[SimDevice enableCarPlay:error:]` (CoreSimulator, not SimulatorKit;
   callable from a command-line process) launches the guest's CarPlay app
   and connects `com.apple.CarPlayApp.session`. Starting a session that is
   running is harmless; **ending one that isn't poisons the guest's
   bridge**: `enableCarPlay:NO` fails, and from then on every request, a
   start included, fails with `EINVAL` "CarPlayServices controller already
   inactive when inactive state requested" until the bridge
   (`com.apple.CoreSimulator.bridge`) restarts. Restarting the bridge under
   a live session in turn sends carkitd into a connect/disconnect loop
   (~800 session updates a second, then a crash). So baguette only ever
   starts a session.

Then the dashboard dies on `-[CARSession appearancePreference]`
(unrecognized selector, from `-[DBEnvironmentConfiguration
effectiveVehicleAppearancePreference]` while drawing the wallpaper): the
simulator's CarKit lacks it. CarPlayTemplateUIHost likewise asks
`CPSTemplateInstance` for `vehicleSupportsDestinationSharing`.
`Injected/CarPlaySupport` adds both where missing (→ `0`, → `NO`). It is
armed in the device's launchd `DYLD_INSERT_LIBRARIES` (merged by
`InjectedDylibs`), so every process in the guest loads it, and two rules
came from breaking a simulator:

- **Outside `CarPlay` and `CarPlayTemplateUIHost` it returns at once**
  (`getprogname()`), before touching the runtime. A version that called
  `objc_getClass` from an `objc_addLoadImageFunc` callback — which holds the
  runtime lock — aborted every new process in the guest.
- **Inside them it `dlopen`s CarKit and CarPlaySupport first**, then adds
  the methods. `dlopen` returns once their classes are registered; dyld's
  add-image callback alone sometimes ran before that, found no class and
  patched nothing. It logs `added -[CARSession appearancePreference]` under
  `com.tddworks.baguette.carplay`.

The CarPlay app isn't running until a session starts, so arming the patch
before the session is enough: every instance carries it, and nothing is
ever restarted. Restarting it (`launchctl kickstart -k`) was worse than
useless — a CarPlay app blocked on carkitd misses the SIGTERM, launchd
SIGKILLs it (`XPC_EXIT_REASON_SIGTERM_TIMEOUT`), and macOS shows the user
"CarPlay quit unexpectedly".

### The order, and where each step lives

`TVOutCarAttachment` owns the order; `CarConnection` has one member per
outside call, played by `System/SimulatorCarConnection` and
`System/CoreSimulatorCarPlay`; `CarState` decides what counts as attached.

| Step | Call | Why here |
| --- | --- | --- |
| Find the car | `simctl io enumerate` → `TVOutCar.among` (the TVOut screen) | no TVOut, no car |
| Describe it | write `extended_display.plist` (`TVOutCar.description`) | must exist before the hotplug |
| Build its digitizer | `IndigoHIDMessageToCreateCarPlayService(1)` | touches need the service |
| Arm the patch | `CarPlaySupport.dylib` into the launchd `DYLD_INSERT_LIBRARIES` | the session launches the CarPlay app |
| Plug TVOut in | `simctl io <udid> screenConfig --display=2 power on` when it is off; reattaching turns one that is on `off`, waits half a second, then `on` | only the hotplug reads the file |
| Start the session | `-[SimDevice enableCarPlay:YES]`, at once | needs the patch armed, not the car display: started with no wait after the hotplug, CarPlay comes up (measured) |
| *— `attach` returns here: the stream binds now —* | | the rest settles on the attachment's serial lane, under the live picture |
| Wait for the dashboard | `launchctl list` until `UIKitApplication:com.apple.CarPlayWallpaper[…]` runs (`GuestJobs`), at most 10 s | the wallpaper app starts only once the dashboard has its session, 3–8 s in; the CarPlay app's own process starts before that |
| Withdraw the description | delete `extended_display.plist` | a carkitd started while it exists loops at the next boot |
| Let it draw | 3 s | the first frame lags; a still sooner is black |

`CarPlay.settle()` waits for that lane. A stream never calls it — the
dashboard comes up on its live picture — but a still (`screenshot`) and a
gesture script (`input`) do, through `CaptureSource.screen(on:)` /
`input(on:)`: one wants the dashboard drawn, the other its session up, and
both are processes that exit, which would otherwise take the withdrawal
with them.

**Attached means CarPlay's dashboard shows on the car** (`CarState`): a
powered TVOut with no dashboard is `plugged`, not attached. That is what an
attach leaves when its process dies before the session starts; counted as
attached, it was never finished and streamed black. Attaching such a car
starts its session again and leaves the screen on — its dashboard may
still be coming up — while reattaching replugs it.

### Why the stream binds at the plug-in

The guest draws its dashboard at its own pace — a car display ~0.7 s after
the hotplug, the CarPlay app ~2 s, the wallpaper 3–8 s — and nothing on the
host makes that faster. Until 0.5.3 the attach held the stream back for all
of it, plus fixed sleeps; now the stream binds as soon as TVOut is powered
and the session started, and the dashboard comes up on the live picture.

```
BEFORE (0.5.3) — the stream waits for everything
 t(s)  0        2        4        6        8        10       12       14
       ├────────┼────────┼────────┼────────┼────────┼────────┼────────┤
attach │█ enumerate (×2)
       │ █ arm patch (launchctl getenv + setenv)
       │  ▌power OFF ░░ sleep 0.5 ▌power ON ░░░░ sleep 1.0
       │                                   ▌enableCarPlay
       │                                    ⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳ poll launchctl list
       │                                    (wait for the dashboard, 3–8 s)
       │                                              ▌delete plist
       │                                               ░░░░░░░░ sleep 3
stream │· · · · · · · · · · · · · · · · · · · · · · · · · · · · ▶ binds ~13 s

AFTER — the stream binds at the plug-in; the guest settles behind it
 t(s)  0        2        4        6        8        10       12       14
       ├────────┼────────┼────────┼────────┼────────┼────────┼────────┤
attach │█ enumerate
       │ █ arm patch
       │  ▌power ON (no OFF pulse, no sleeps)
       │  ▌enableCarPlay (no wait for the car display)
stream │   ▶ binds ~0.8 s ───────────────────────────────────────────────▶
pane   │   ▓▓▓▓▓▓▓▓ black car ▓▓▓▓▓▓▓│ dashboard comes up on the stream
lane   │   └▶                         │
(bg)   │      ⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳⟳ wait for the dashboard
       │                              ▌delete plist ░░░ sleep 3
CLI    │  screenshot / input → settle() waits here, so a still shows the
only   │  dashboard and an exiting process never leaves the plist behind
```

```
                     the guest's own pace (the same for every host)
                    ┌──────────────────────────────────────────┐
 plug TVOut in ───▶ │ backboardd makes it a car    ~0.7 s       │
                    │ CarPlay app launches         ~2 s         │
                    │ dashboard / wallpaper        ~3–8 s       │
                    └──────────────────────────────────────────┘
   before: the stream waited for this box, then 3 s more  → ~13 s
   after:  the stream starts at "plug TVOut in"           → ~0.8 s
```

Measured on a cold-booted iPhone 18 Pro (iOS 27.2): 0.5.3 took 13.3 s
to its first CarPlay frame; the plug-in now takes 0.76 s, of which ~0.6 s
is arming the patch through `launchctl` — arming it at boot is the next
step.

"Attached" is TVOut powered (`screenProperties.powerState`): only baguette
powers it, and `enumerate` lists TVOut whether it is on or not, so it
can't say. Reattaching runs the same steps; it never ends
the session. Capture needs nothing new: the framebuffer binder finds
the car's surface once TVOut is on, and `IndigoHIDTouchTarget.carPlay`
reaches its digitizer. A CoreSimulator without `enableCarPlay:error:`
falls back to Simulator.app's menu.

### Dead ends

- **Screen 3 (`Wireless`) as the car.** Lit by `screenConfig --display=3
  power on`, sized freely (any mode 320×200…3840×2160), given
  `setCurrentMode:pixelSize:carPlayProperties:` with
  `SimCarPlayPropertyKey{Stark,HasTouchScreen,…}`: always `AirPlay`.
  QuartzCore's `-[CAWindowServer _detectSimDisplays]` maps framebuffer types
  2 and 3 to wireless, and there is no CarPlay kind.
- **`carPlayProperties` on TVOut.** Accepted and read back by
  `screenProperties`, but backboardd never looks at them; and
  `setPowerState:` wipes them (`newCarPlayProperties=nil`). TVOut accepts
  only its own modes (`DisplayManagerError 7 Unsupported Mode` at 800×480).
- **Creating a screen.** `createScreenWithProperties:…` answers `Invalid
  properties or mode`; `creatableScreenProperties` is empty for every
  profile.
- **carkitd's synthetic session.** `acquireSyntheticCarPlaySessionWithDescriptor:reply:`
  (entitlements `com.apple.private.carkit` +
  `com.apple.springboard.testautomation`) dials a car at `fe80::1%lo0:7000`
  and dies at `com.apple.carkit.sessionRequestHandler … No such process`:
  the runtime has no AirPlay sender.
- **An injected stand-in `CARSession`** driven into
  `sessionDidConnect:` builds DashBoard's scenes on a forced car display,
  and still draws nothing without the file above.
- **Screen 2 lit without the file.** backboardd clones the phone onto it
  and the frame stays black on Xcode 27.0 — the "no external screen
  renders" of the first investigation was this, not a capture limit.

## A real iPhone: Apple's CarPlay Simulator is the car

Spiked 2026-10-01 (Xcode 27.0) and again 2026-11-29 (Xcode 27.2, macOS 27,
an iPhone 18 Pro Max on iOS 27.2.1 on a cable). A phone on a cable has no
TVOut to plug a car into; the car is **Apple's CarPlay Simulator**
(Additional Tools for Xcode, bundle `com.apple.CarPlaySimulator`). It
authenticates as a car with Apple's own credentials, so it needs no
accessory identity — the thing every third-party receiver below lacks.

### What it does on its own

Launched with a phone on the cable, it **connects without a click**: its
window is titled `CarPlay Simulator - <phone name>`, shows "Connecting to
<phone>", then the car's own *Automaker UI* home with a CarPlay icon. A
driver taps that icon to enter CarPlay; so does the user, in the pane —
baguette streams the car's screen as it is, Automaker home included, and
never enters CarPlay for them. Device Hub's built-in CarPlay Simulator
(right-click a cabled phone) is the same plug-in inside Device Hub's own
window, among its phone windows; the standalone app's windows are the
unambiguous ones. On a simulator Device Hub greys the item out — the
plug-in says `CarPlay requires a physical iPhone.`

The window (760×708 points, the *Standard* configuration) is a toolbar, the
car's screen, and the car's controls — back, Home, Siri, a rotary knob,
media keys. The **whole window is the plane**: streamed as it is and touched
anywhere, so the car's own controls (connect, Home, the knob) work from the
pane too. Cropping to the car's screen was tried and dropped — it needed
measured insets and hid the controls a driver uses.

### Connecting the session

The car's window has its own connection control: a toolbar button whose
Accessibility description is the session's state — `Disconnected`,
`Connecting` or `Connected`. Pressing it (`AXPress`) while `Disconnected`
starts CarPlay on the phone, with no pointer and no focus change; it is the
phone's counterpart of a simulator's `enableCarPlay:`. A phone that is
locked lets it go `Connecting` and fall back to `Disconnected` after ~10 s;
unlocked, it reaches `Connected` within ~3 s and the car's screen shows the
phone's CarPlay home. Tapping the CarPlay icon on the car's own home does the
same, but needs the pointer.

So attaching is: (re)launch CarPlay Simulator if it shows no car for the
phone, wait for the window, press connect if the session is `Disconnected`,
and wait — bounded — for `Connected`; a session that never connects is
reported, naming the likely cause (the phone is locked). `isAttached` is a car
*and* a connected session. The window exposes other named controls too —
Navigation, Appearance Modes, View Areas, Take Screenshot, Start Recording,
the knob's arrows — none of them used yet.

### The domain

The phone plays the same `carPlay` ability (see [the domain](#the-domain-one-carplay-two-cars)),
with this car:

```
iPhone/CarPlay/
├── PhoneCarPlay ◆                a CarPlay: attach() opens CarPlay Simulator, waits for this phone's car,
│                                 and connects its session
├── CarPlaySession ◇              the car's CarPlay session: disconnected · connecting · connected
├── CarPlaySimulatorCar ◇          its window for one phone — pick(among: [HostWindow], phone:) ·
│                                 its frame (the whole window, the plane)
├── HostWindow ◇                  a window on this Mac: number · owner · title · frame
├── MouseEvent ◇                  down · drag · up at a point on the Mac's screen
├── CarPlaySimulator ◆            Apple's app — windows() · open() · quit() · session(of:) · connect(_:)
│                                                                                   @Mockable role
├── Mouse ◆                       the Mac's pointer — perform([MouseEvent]) → Bool   @Mockable role
└── Internal/
    ├── CarPlaySimulatorDigitizer ◆   a Digitizer: fingers as fractions → MouseEvents across the window
    ├── CarPlaySimulatorDisplay ◆     a Display: resolve() → the car's binding · screen() · input()
    └── System/                       HostCarPlaySimulator (NSWorkspace, CGWindowList) ·
                                      CarPlaySimulatorControls (the window's Accessibility tree) ·
                                      HostMouse (CGEvent) · CarPlaySimulatorScreen (ScreenCaptureKit)
```

`DigitizerTouch` — the phone's own gesture-to-finger translation — is reused
unchanged: only where the fingers go differs. One finger only; a second one
answers false, as do presses, keys and scrolls (`{"ok":false}`), since a
mouse is one pointer. The car's own controls are part of the plane and
tapped like the rest.

Laws, each with one owner:

| Law | Owner |
| --- | --- |
| a phone's car is the CarPlay Simulator window titled for **that** phone, never another phone's | `CarPlaySimulatorCar.pick` |
| a finger lands on the car's window, mapped against its frame *now* — the user may move it | `CarPlaySimulatorDigitizer` |
| attaching opens the app, waits for this phone's window and connects its CarPlay session with the car's own connect button; it never taps inside CarPlay for the user | `PhoneCarPlay` |

### Capturing it

An `SCStream` on `SCContentFilter(desktopIndependentWindow:)` delivered ~30
fps of live CarPlay, **every frame an IOSurface-backed `CVPixelBuffer`** —
exactly what `Screen.start(onFrame:)` hands the encoders. Two details:

- A command-line process must open its WindowServer connection first
  (`CGMainDisplayID()`), or ScreenCaptureKit asserts `CGS_REQUIRE_INIT`.
- Size = window frame × `filter.pointPixelScale`. Asking for 2× without it
  captured the window at 1× into a corner of a 2× buffer.
- Use the completion-handler APIs and bound every wait (5 s), as the Mac
  family's `ScreenCaptureKitFeed` does, and register an `SCStreamDelegate`:
  it says why a capture stopped. A process wedged mid-capture — one stuck
  in an unanswered `await` — blocks every other capture of the same window
  ("application connection being interrupted") until it exits.

Needs **Screen Recording** for the process running baguette (for a
terminal inside an IDE, the IDE).

### Clicking into it

| Tried | Result |
| --- | --- |
| `CGEvent.postToPid` with the window id set on the event | Ignored — 0 pixels changed, with permission granted |
| Global events (`.cghidEventTap`) at the window's position | Tap opened Music; a 12-step drag scrolled a list; the window's Home button worked |
| Global events while another app is frontmost | Swallowed: the first click only activates the window (toolbar greys, nothing fires) |

So `HostMouse` does: activate CarPlay Simulator → wait 50 ms → post
down / drag… / up → wait 50 ms for the queue to drain → warp the cursor
back → re-activate the app that was frontmost. Measured: focus returns to
the previous app and the cursor to within a pixel. Without the drain
wait, the warp ran before the drag finished and the cursor ended ~650 px
away. Polling `NSWorkspace.frontmostApplication` for the activation doesn't
work without a run loop — it never updates — so the wait is fixed.

Consequences the user sees: CarPlay Simulator flicks to the front for each
gesture; it must be on screen (another window covering it is fine,
activation raises it; minimised or on another Space is not). Needs
**Accessibility** (`CGPreflightPostEventAccess`); without it events are
dropped silently, so the rail must report the missing permission.

### Dead ends

- **Getting frames from inside CarPlay Simulator.** `DYLD_INSERT_LIBRARIES`
  is ignored (Apple-signed with `com.apple.private.*` entitlements), and
  re-signing strips the entitlements it needs to reach the phone.
- **Loading its `CarPlaySDK.framework` in baguette.** The iPhone
  authenticates a car through
  `com.apple.security.attestation.access`, which only Apple-signed code holds.
- **DiPlay / xcertplay** (Android CarPlay receivers). They authenticate with
  an MFi chip, a remote signer, or an accessory key recovered from Carlinkit
  firmware (DiPlay's release APK), and are GPL-3.0 / AGPL-3.0. Apple's
  CarPlay Simulator already plays the car with Apple's own authentication.
  They can't drive the simulator either — see [Being the car](#being-the-car-playport-and-its-family).

### Being the car: PlayPort and its family

Tested 2026-10-02 on macOS 27 with a USB-attached iPhone 13 Pro Max
(iOS 27). Scripts and logs weren't committed.

[PlayPort](https://github.com/youcci/playport) streams real-iPhone CarPlay
into a browser, and its frame is exactly the CarPlay screen: it plays the
**car**, tells the phone the size it wants in its AirPlay `/info` reply,
and the phone encodes only that screen as H.264. Nothing is cropped,
because there is no window. It is a JVM port of
[DiPlay](https://github.com/shihabal3amri/DiPlay) / xcertplay;
[LoopLink](https://github.com/umarz317/LoopLink) is the same receiver as an
Android head-unit app. All of them are GPL-3.0.

**They can't help the simulator.** A receiver needs a phone that sends
AirPlay, and the simulator runtime has no AirPlay sender (carkitd's
synthetic session dies at `No such process`, above), and no iAP2,
accessory or Bluetooth daemon either.

**With a real iPhone it works end to end; the accessory identity is
what decides it.** Run step by step on this Mac with PlayPort unchanged,
first with a self-signed `identity.pk8` / `certificate.p7b`, then with an
Apple-issued pair (`O=Apple Inc., OU=Apple Accessories`):

| Step | Result |
| --- | --- |
| PlayPort advertises `_airplay._tcp` | ✅ (on a spare `--airplay-port`; macOS's AirPlay Receiver holds 7000) |
| `bt-bridge` finds the phone's "Wireless iAP v2" SDP record | ✅ only after a fresh `performSDPQuery` — it reads the Mac's cached records, and a stale cache reports "does not expose the iAP2 service" |
| RFCOMM channel opens, iAP2 link comes up | ✅ |
| The phone accepts the accessory certificate | self-signed: ❌ `AuthenticationFailed`, the phone shows **Accessory Not Supported**. Apple-issued: ✅ `wireless bootstrap accepted` |
| Wi-Fi handoff | ✅ only with the passphrase: the phone refuses a handoff to a secured network without one (`passphrase is required for secured Wi-Fi`), even a network it already knows. macOS also hides the SSID from a process without Location Services, so both are passed explicitly |
| AirPlay `pair-setup` / `pair-verify` / `auth-setup`, encrypted control | ✅ the phone connects from its Wi-Fi address |
| CarPlay session | ✅ `iPhone14,3`, iOS 27.0, about 4 s after start |
| Video over PlayPort's `/ws` | ✅ H.264 1280×720 at ~27 fps (216 frames in 8 s); the first frame decodes to the bare CarPlay screen |

That is the frame the pane wants: 1280×720 and nothing around it, against
758×443 from cropping the CarPlay Simulator window (below). The resolution
is whatever the receiver asks for in `/info`.

The phone accepts only an Apple-issued accessory certificate. The pair
PlayPort documents was extracted from Carlinkit dongle firmware and is
shared publicly. Apple can revoke it in an iOS update. Baguette does not
download it at runtime. Builds can be provisioned with an identity for direct
use; the source snapshot excludes the files. A custom directory takes
precedence over bundled files; a bad override never selects a different
identity. See [identity packaging](identity.md).

**USB still authenticates, but Mac port roles do not rule it out.** The
native receiver tested on 2026-11-29 opens `com.apple.carkit.service` through
lockdown/usbmuxd, with the trusted Mac's TLS identity. iAP2 travels inside
that service; the phone's NCM network carries the receiving session. This
corrects the earlier assumption that a Mac needed a USB device-mode port.
PlayPort's wireless-only implementation did not establish that limitation.

The protocol side would port. CryptoKit, CommonCrypto and attaswift/BigInt
reproduced PlayPort's X25519, Ed25519, HKDF-SHA512, ChaCha20-Poly1305,
AES-CTR, SRP-6a (3072-bit) and P-256 identity signing byte for byte. On
the platform side, `NWListener` Bonjour, VideoToolbox (decoding PlayPort's
avcC + Annex B frames to IOSurface-backed buffers) and IOBluetooth RFCOMM
all worked. A Swift port of GPL code stays GPL, so it could only ship as
a separate helper process that loads a user-supplied identity.

**Without an identity**, what works over USB is Apple's CarPlay Simulator, which
attaches through Apple's own device connection and authenticates with
Apple-signed credentials. Capturing its window is the
[real-iPhone](#a-real-iphone-apples-carplay-simulator-is-the-car) design,
which streams the whole window, the car's controls included.

## Known limits, and why

- **Portrait externals are rejected.** `acceptsExternal` requires
  landscape — strictly wider than tall, so a square surface is out too —
  and ≥ 50,000 px². The landscape rule is what keeps a portrait phone
  plane out of the external pane; mirroring SpringBoard there is worse
  than showing nothing because it looks like it worked. There is no
  longer an upper size bound — 1080p and 4K externals bind fine.
- **The CarPlay menu entry may attach nothing while the plain
  resolutions work** (iOS 27.0 beta). The rail reports either as an
  "External display" and names its size, so there's nothing to change on
  this side — but it does mean CarPlay's *brand chrome* (the
  `carplay-frames/` registry) may be dressing a screen that isn't
  CarPlay.
- **Attaching replugs TVOut**, so CarPlay reconnects to the car, and the
  device's launchd keeps
  `CarPlaySupport.dylib` in `DYLD_INSERT_LIBRARIES` until it reboots. Only
  an iPhone has a TVOut screen to be a car. See
  [Xcode 27](#xcode-27-attaching-carplay-without-simulatorapp).
- **CarPlay streams MJPEG regardless of the format picker.** It is a mostly
  static screen and H.264 starves without an IDR cadence the guest
  doesn't produce; MJPEG paints the first seed and holds it.

## Baguette as a physical iPhone's car (native USB)

The native receiver lives entirely in the iPhone family, behind the existing
`CarPlay` / `Display` / `Screen` and `Digitizer` roles. The external USB/TLS calls are dynamically bound
to libimobiledevice; Baguette implements the accessory link,
authentication, pairing, encrypted control, video framing and HID messages.

The native route is explicit: `BAGUETTE_CARPLAY_RECEIVER=native`, with
an optional `BAGUETTE_CARPLAY_IDENTITY_DIR` override; otherwise it uses the
identity provisioned into the build’s resource bundle.
Listing a device never loads the key or opens the accessory service.
`ReceivingCars` shares a car across fresh device lookups; `SharedScreen`
shares its video across viewers. A display without a decoded picture fails
closed, and two contacts are refused rather than reduced to one.

On 2026-11-29 an explicitly selected, USB-attached **iPhone 13 Pro Max** accepted
Baguette's identification, certificate and challenge response in **0.85 s**.
After the user accepted its CarPlay prompt, a native session completed
pair-setup, pair-verify, auth-setup, session/stream SETUP and RECORD; the first
**1280×720 H.264 picture decoded in 1.66 s**. These are measured runs, not timing
guarantees. Opt-in tests are in `NativeCarReceiverTests` and
`HostAccessoryBytesTests`; their phone and identity directory come from
`BAGUETTE_CARPLAY_TEST_PHONE` / `BAGUETTE_CARPLAY_IDENTITY_DIR`. Set
`BAGUETTE_CARPLAY_TEST_VIDEO=1` only for the picture test.

Protocol details that matter:

- iAP2's phone challenge is already a SHA-256 digest. P-256 signing must not
  hash it again; the wire signature is fixed-width `r || s`.
- An empty link ACK is nine bytes, with no payload checksum. Control messages
  can span link packets. A zero retransmission timeout stays disabled.
- The car's Bonjour identity and its iAP2 start-session invitation must agree.
  The receiving listener binds the selected phone's NCM address, not a network
  belonging to another connected iPhone.
- Pair-verify's final response is cleartext; encrypted control starts after
  that response. The read/write key names are from the controller's viewpoint.
- Video packets authenticate their complete 128-byte headers. Configuration
  packets do not advance the picture nonce; a failed tag closes the parser.
- Event-channel replies are HTTP responses, not incoming control commands.

**The car's screen is chosen, not fixed.** The receiver describes the
`CarScreen` chosen for the car — `1280×720`, 200 mm, unless another is chosen
([HomeView](../homeview/README.md)'s: 1088×1088, 125 mm; see
[The car's screen is chosen](#the-cars-screen-is-chosen)). A safe inset becomes one full-screen `viewAreas` entry
whose `safeArea` is inset on every side with `drawUIOutsideSafeArea`, so the
wallpaper fills the rounded corners and CarPlay's controls stay inside; the
touch descriptor's range follows the pixels. A different screen chosen
while attached stops the car and starts a new session. A simulator's TVOut
can't follow: `simctl io … screenConfig geometry` accepts only TV modes
(640×480, 720×480, 1024×768, 1280×720, 1920×1080, 3840×2160 measured on
iOS 27.2), so it and Apple's CarPlay Simulator refuse any screen but the
standard one.

The first receiver advertises H.264 and touch. It does not advertise audio or
HEVC. Wireless bootstrap and audio remain separate work; the simulator's TVOut
path is unchanged.

The native browser pipeline was also exercised end to end: **143 JPEG frames
in five seconds**, a tap switching the app grid to the dashboard, and a swipe
to the next app page during an eight-second stream. JPEG delivery counts are
not a video-rate guarantee: unchanged pictures are suppressed by the existing
stream pipeline.

## The car's screen is chosen

Designed and built 2026-12-05.

**The car's screen is the car's setting.** It is the `CarScreen` the car tells
the phone it has — Apple's own word for what a car describes when CarPlay
connects: pixels, physical size, view areas, safe area. A real car has one
screen and every passenger sees it; baguette's car is the same. It is
`CarScreen.standard` (`1280×720`) unless another is chosen for it, such as the
one a model that shows CarPlay supplies ([HomeView](../homeview/README.md):
`1088×1088`, 125 mm, a 44 px inset). The car is told with `choose(screen:)`, as
it is told its receiver with `choose(receiver:)`; the server remembers it per
phone beside the receiver (`CarPreferences`), so the page, another tab and the
CLI agree on the car's screen.

```
POST /devices/:udid/carplay-receiver  {"screen":"homeview"}   # or null: the standard screen
GET  /devices/:udid/carplay-receiver
  → {"receiver":"native","screen":"homeview","screens":[{"id":"homeview","displayName":"HomeView"}]}
```

`screens` lists the models that show CarPlay whose car screen this car takes.
Choosing one is the only thing that changes the car's screen: the car
reattaches once at it and every viewer already watching follows
(`SharedScreen.restart`). Streams show the car as it is — `display=carplay`
streams the square picture while the car has HomeView's screen, and
`stream.3d.*?model=homeview` is refused by name while it does not. The page asks
the car for its screen and renders it: inside the model whose screen it is, or
flat. On the pane the choice reads **Standard | HomeView**.

**Why not per stream.** The first cut let each stream tell the car its screen —
a flat stream asked for `1280×720`, a HomeView stream for `1088×1088` — and the
last to connect won. Two viewers restarted the phone's CarPlay back and forth,
the choice lived in one browser's storage where the CLI and other tabs could
not see it, and a stream that did not reconnect showed the wrong shape.

**The trade-off.** Choosing HomeView's screen changes the car for every viewer
of that phone's CarPlay, the CLI included, until someone chooses the standard
screen again. That is the one-car model, on purpose.

**Words.** A model that shows CarPlay *supplies* a car screen; it is not where
the car is put, so nothing here is a "housing" or a "skin", and "head unit"
stays what CANONICAL_MODEL keeps it from meaning — the car. The flat brand art
(`plain`, `cupra`) remains a CarPlay *frame* drawn around the standard screen.

A car whose screen is its own takes only the standard screen (`CarPlay.takes`):
Baguette's native receiver takes any screen it can describe; a simulator's TVOut
(TV modes only) and Apple's CarPlay Simulator window (a fixed shape) refuse
another by name.

## CarPlay Simulator window titles and bundled identities

A connected car on 2026-11-29 showed the plain phone name (`han’s iPhone`)
as its window title. Earlier tests only covered `CarPlay Simulator - <name>`,
so the app could show a working car while Baguette reported no car.
`CarPlaySimulatorCar` accepts both exact titles, with the same owner and
nonempty-frame checks; substring matching would select another phone’s car.

The live check also found CGWindow titles entirely hidden while Accessibility
still exposed the full window title. `CGPreflightScreenCaptureAccess()` was
false: the car was connected, but its launcher lacked Screen Recording.
`CarPlaySimulator.canCapture` now distinguishes this from an absent car. Both
attachment paths and display binding explain the permission requirement;
attachment refuses before quitting or relaunching the working app. Native USB
does not capture a Mac window and needs no Screen Recording permission.

Connection checks use the car’s current window frame on each attempt.
The Connected toolbar button is a status indicator, not a disconnect action.
To disconnect, close only the selected phone’s car window and wait for it to
disappear. Connect recreates it through Sessions → the exact phone name.
The app and other phones’ windows stay running.

`AccessoryIdentity` owns custom-over-bundled precedence. `HostAccessoryIdentity`
only resolves the resource directory beside the actual executable (following
Homebrew’s symlink), through `Bundle` so Mac `Contents/Resources` layouts work,
and reads bounded files. `PhoneCars` stores a nil directory
for bundled identity; clearing the field removes a saved custom override.
The existing `ReceivingCars` factory still loads identities lazily when the
selected native receiver connects. Device listing does not read keys.

Build provisioning copies a supplied identity into the resource bundle;
release credentials come from the build environment. Provisioning commands
live in [identity.md](identity.md).
