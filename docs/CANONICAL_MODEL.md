---
description: The normative domain model baguette binds to — the tree from Devices down, the words the CLI and the page use, every law and its one owner, and the bounded contexts; read before adding or changing a Domain type, an @Mockable abstraction or where a rule lives.
---

# baguette — the canonical model

> ONE tree. The CLI, `baguette input`, the `serve` page and its plugins all
> drive it; none of them adds a rule to it. A node is here because a user can
> name it (a verb, a flag, a card on the page), and a rule lives on **the node
> that holds the data it needs** (tell, don't ask).
>
> **Answers:** what is true — the nodes, the words, the laws and their owners.
> **Next:** [ARCHITECTURE.md](ARCHITECTURE.md) for how a tap travels through
> the layers, and each feature's `design.md` for the private-API research.

## 0 · How to read it

| Mark | Means |
|---|---|
| **◆** | a domain object or `@Mockable` role with commands — it can refuse |
| **◇** | a value — it answers, and cannot be told anything |
| **DERIVED** | computed from other nodes, never stored |

**The words are the ones the user types and sees**: the CLI verbs and flags,
the wire `type` names, the page's cards (*Defaults*, *Network*, *Location*),
and Apple's own where we have none (*cover*, *unfolded panel*, *Device Hub*).
Their exact syntax is in [commands.md](commands.md) and [wire.md](wire.md). An abstraction is named for the role it plays — `Touch`,
`Screen`, `Hinge`, `Subprocess` — never for a pattern (`Port`, `Service`,
`Manager`, `Repository`); aggregate persistence takes the plural (`Simulators`,
`Chromes`). See [AGENTS.md](../AGENTS.md#naming-the-abstractions).

| A word | Means here, and only here |
|---|---|
| **device points** | the unit of every coordinate and of the `width` / `height` beside it; never normalized, never pixels |
| **display plane** | one of a device's screens as baguette drives it: `phone` or `carPlay` |
| **panel** | one of a foldable's own screens: the **cover** (`primary`) or the **unfolded** panel (`secondary`) |
| **lit panel** | the panel the hinge lights now; everything that touches or shows the phone plane follows it |
| **binding** | a display plane's framebuffer *and* digitizer, chosen together |
| **target** | a HID digitizer registration — a constant some create-service message registered, never a number computed |
| **CarPlay** | a device's CarPlay: the ability to show it on a car, attached or not — the `carPlay` plane is its display |
| **car** | what CarPlay is shown on. A simulator's car is its TVOut screen (`TVOutCar`); a physical phone's is either Apple's CarPlay Simulator window (`CarPlaySimulatorCar`) or Baguette's native authenticated receiver (`ReceiverCarPlay`). Never "external display", never "head unit" |
| **attach** | plug a car in, so CarPlay shows on it |
| **car screen** | the screen a car tells the phone it has (`CarScreen`): pixels, physical width, and the safe inset that keeps CarPlay's controls clear of rounded corners. The phone draws CarPlay at exactly that size |
| **housing** | what a car is mounted in: none (its flat head unit) or a model that shows CarPlay (HomeView). A setting of the car, chosen by the user and remembered per phone — never of a stream. Never "skin", never "frame" (a frame is the flat head-unit art) |
| **injected** | a capability delivered by a dylib in the guest (`motion`, `network`, camera): only apps launched after it is armed see it |
| **heal** | reclaim the input surface Device Hub took: restart backboardd |

## 1 · The tree

```text
Devices  ◆                                  EVERY DEVICE — one list from every source: `list` ·
│                                           find(id) · require(ability, of: id)
└── Device  ◆                               ONE DEVICE — id, name, kind ◇ (platform × reality × model),
    │                                       state ◇ (off · starting · ready · unavailable)
    ├── abilities → Abilities  ◇         WHAT IT CAN DO — require(.location) → the role; names
    └── input() → Abilities  ◇           ITS SCREEN'S INPUT — the roles below, each made once, so a
        │                                   finger lifts where it went down. `ok` = sent, not landed
        ├── Touch  ◆                        tap · swipe · touch1 · touch2 · twoFingerPath, in device points
        ├── Hand  ◆                         SEVERAL FINGERS AT ONCE — fingers(from:to:size:duration:); IOKit's
        │                                   hand transducer. Played by the touch (register(.hand, playedBy:
        │                                   .touch)), so both are one object; a screen without one refuses
        │                                   `fingers` by name ([touches](features/touches/design.md#several-fingers))
        ├── buttons → ButtonLayout  ◇       ITS BUTTONS — button(named:); each a Button ◆ (name ·
        │                                   placement ◇ body | remote | toolbar · press(holding:
        │                                   Hold ◇)) that presses itself: the simulator's HIDButton ·
        │                                   IndigoButton · DoublePress · EdgeSwipe · DeviceHubButton,
        │                                   Android's KeyEventButton ([buttons](features/buttons/design.md))
        ├── Key  ◆                          the keyboard — key(_:modifiers:duration:)
        ├── Scroll  ◆                       the wheel — scroll(deltaX:deltaY:)
        └── Gesture  ◇ (GestureRegistry)    an act of ONE of them, named by the wire `type`: Tap · Swipe ·
                                            Touch1 · Touch2 · Pinch · Pan → Touch; Fingers → Hand;
                                            Press → ButtonLayout;
                                            Keystroke · TypeText → Key; WheelEvent → Scroll.
                                            parse(dict); execute(on:) its role, refused by name without it
        sources (one per device family):    SimulatorDevices (the tree below) · CompanionDevices ·
                                            CoreDevicePhones (screen, touch, hand, accessibility, pasteboard, carPlay —
                                            Apple's CarPlay Simulator or the native receiver as the car) ·
                                            AndroidDevices (listed through adb; no abilities yet) ·
                                            MacDisplays (screen, touch, scroll, key, type; only when asked for)

Simulators  ◆                               THE SIMULATOR FAMILY — a device set (default or --device-set)
└── Simulator  ◆                            ONE SIMULATOR — udid, name, state, runtime, device type;
    │                                       each role below is one of its abilities
    │                                       boot() · shutdown(); canAcceptInput DERIVED (booted)
    ├── displays → Displays  ◆              ITS SCREENS
    │   ├── phone: Display  ◆              the device's own screen — follows the lit panel
    │   └── panel(cover | unfolded)  ◆     one panel pinned, the hinge not asked (the 3D book)
    │       Display: resolve() → DisplayBinding ◇ · screen() → Screen ◆ · input() → HID ◆
    │                observedScreen() → AXScreen ◇ · input(expected:) for --expected-screen
    ├── carPlay → CarPlay  ◆                ITS CARPLAY — isAttached · attach() · reattach();
    │   │                                   display: Display ◆ (the car's screen + touch); never attached
    │   │                                   implicitly. One ability, played by each family with its own car:
    │   ├── SimulatorCarPlay  ◆             a simulator's — its car is its TVOut screen:
    │   │   └── TVOutCar  ◇                 described to the guest (TVOutCarAttachment ◆ owns the order;
    │   │                                   CarConnection ◆ the calls)
    │   ├── PhoneCarPlay  ◆                 a physical phone's — its car is Apple's CarPlay Simulator:
    │   │   └── CarPlaySimulatorCar  ◇      its window for the phone, streamed and tapped whole; the
    │   │                                   session (CarPlaySession ◇) connected by the car's own button
    │   ├── ReceiverCarPlay  ◆              a physical phone's — its car is baguette's native receiver,
    │   │                                   with a bundled or custom accessory identity: ReceivingCar ◆
    │   └── housing  ◇                      WHAT THE CAR IS MOUNTED IN — none (its head unit) or a model
    │                                       that shows CarPlay (HomeView); remembered per phone with the
    │                                       receiver (CarPreferences). The car's screen is its housing's:
    │                                       CarScreen.standard, or the housing model's car screen
    ├── appleTVInput → AppleTVInput  ◇      AN APPLE TV'S INPUT — its SiriRemote ◇ (buttons on target 21)
    │                                       and an ExternalKeyboard ◆ (keys on 100), over one
    │                                       IndigoConnection ◆; a tvOS simulator registers these for
    │                                       buttons · key · type and nothing to touch
    │                                       ([apple-tv](features/apple-tv/design.md))
    ├── visionProInput → VisionProInput  ◇  A VISION PRO'S INPUT — its Home, a HeadsetButton ◇ (button
    │   │                                   message 0 on target 0xC8), over one IndigoConnection ◆; a
    │   │                                   visionOS simulator registers it for buttons · viewpoint · touch
    │   │                                   and nothing to turn or type into ([vision-pro](features/vision-pro/design.md))
    │   ├── viewpoint → HeadsetViewpoint ◆  DEVICE HUB'S CAMERA — move(ViewpointMove ◇) · place(HeadPose ◇),
    │   │                                   each a whole PalomaPose ◇ on target 300; one per device
    │   └── hands → HeadsetHands ◆          ITS TOUCH — gaze (GazeRay ◇) and pinching hands, PalomaHands ◇ on
    │                                       target 302; one per device, seeing from the viewpoint's pose
    ├── input → HID  ◆                      ONE INDIGO SURFACE playing Touch · Hand · Key · Scroll and laying
    │   │                                   out the device's buttons; the four abilities share one per
    │   │                                   screen, so keys and presses ride the services gestures warmed
    │   ├── Fill  ◇                         make one named text field hold this text → FillOutcome ◇;
    │   │                                   takes Accessibility, Pasteboard and the screen's input
    │   ├── FoldableInput  ◆                a foldable's keys — hardware and keyboard — through DeviceKeys
    │   └── LitPanelInput  ◆                a socket that outlives a fold: each gesture to the lit panel,
    │                                       a touch on the panel it went down on until it lifts
    ├── hinge → Hinge  ◆                    THE FOLD — angle() · watch(onAngle:) · fold(to:over:)
    │   └── litPanel                        DERIVED — the angle's panel; no reading is folded (cover)
    ├── orientation → Orientation  ◆        portrait · landscape-left · landscape-right · upside-down
    ├── accessibility → Accessibility  ◆    WHAT IS ON SCREEN — describeAll() · describeAt(point:)
    │   ├── AXNode  ◇                       role · label · value · identifier · frame (device points) ·
    │   │                                   children; the root carries AXScreen ◇ (size, orientation, panel)
    │   ├── TextField  ◇                    node.textField: what it shows, secure or not, focused or not;
    │   │                                   reading(of:) → FieldReading ◇ (exact · reformatted · differs)
    │   └── DescribeUI  ◇                   which read was asked for: screen · short · point
    ├── logs → LogStream  ◆                 the unified log, filtered (LogFilter ◇)
    ├── THE CONDITIONS THE APP RUNS UNDER
    │   ├── location → Location  ◆          set(Coordinate ◇) · start(LocationRoute ◇) · clear()
    │   ├── motion → Motion  ◆              injected — publish(MotionIntent ◇) · clear()
    │   ├── network → Network  ◆            injected — apply(NetworkCondition ◇) · clear() · current()
    │   ├── interface → Interface  ◆        appearance · contrast · content size; unknown / unsupported
    │   ├── statusBar → StatusBar  ◆        override(StatusBarOverride ◇) · clear()
    │   └── shake → Shake  ◆
    ├── APPS AND THEIR DATA
    │   ├── apps → Apps  ◆                  install · launch · terminate · open(DeepLink ◇) · installed
    │   ├── notify → Notify  ◆              deliver(RemoteNotification ◇) — its own act, not app management
    │   ├── defaults → Defaults  ◆          read · write · delete — PreferenceEdit ◇ / PreferenceImport ◇
    │   │                                   apply with a Relaunch ◇ (never · always · whenNeeded)
    │   ├── pasteboard → Pasteboard  ◆      Paste ◇ (any unicode) · Copy ◇ (sim → host)
    │   └── photos → PhotoLibrary  ◆        MediaItem ◇
    ├── chrome(in: Chromes) → DeviceChromeAssets  ◇   the bezel, by device TYPE, per panel
    └── deviceModel(in: DeviceModels)  ◇    the 3D model, by device type first, then name — or the one
                                            asked for by id. It shows the device's own screen, or — for a
                                            model of what CarPlay is shown on (HomeView) — CarPlay, on a car
                                            attached with the model's car screen

Chromes  ◆            bezels and profiles by device type — panels(forDeviceName:) says if it folds
DeviceModels  ◆       installed 3D models · DeviceRenderer ◆ · DeviceScene ◆ (the page's 3D book). A
                      renderer draws a DeviceSceneDescription ◇ (the model in its finish, posed) seen
                      from a Device3DCamera ◇ with RenderSettings ◇ (size, background); the device
                      says what feeds the model's screen texture — ScreenTextureSource ◇
                      (device.screenTexture(for:))
Stream  ◆             a framebuffer as MJPEG or AVCC — StreamFormat ◇ · CaptureSource ◇; its frames
                      leave through a FrameSink: stdout, a WebSocket, or a WebRTC viewer
WebRTCViewers  ◆      THE LIVE WEBRTC (WHEP) VIEWERS, by id — admit(offer) → answer · find(id) · hangUp(id)
└── WebRTCViewer  ◆   ONE BROWSER watching one device over WebRTC, with a Stream of its own:
                      new → connecting (STUN) → securing (DTLS) → live → hung up.
                      SessionDescription ◇ (offer in, answer out) · STUNMessage ◇ · RTPPacket ◇ ·
                      H264Packetizer ◇ · SRTPContext ◇ · RTCPFeedback ◇; how much the link takes is
                      its CongestionControl ◆ — TransportWideControl (transport-cc: TransportFeedback ◇ ·
                      SendHistory ◇ · FeedbackClock ◇ · BandwidthEstimate ◇ · Pacer ◇), ReceiverEstimateControl (REMB) or FixedBitrate,
                      picked by CongestionChoice ◇; at the outside world,
                      Datagrams ◆ (its UDP socket) and Handshake ◆ (its DTLS handshake)
CameraSessions  ◆     one virtual camera per server — Cameras ◆ · CameraSource ◇; the device's
                      Camera ◆ (a simulator's: VirtualCamera injected) is what it feeds
Plugins  ◆            installed plugins — PluginManifest ◇ · PluginRoute ◇ · PluginGrants ◆
Bakery  ◇             trusted plugin sources — Checkout ◆ · BakeryOrder ◇ (what a user asks a bakery for, filled from its menu)
CompanionPhones  ◆    the companion-app twin, one source of Devices — not wired: no companion app ships
```

## 2 · The commands, and the node each lands on

| The user does | The node is told | Notes |
|---|---|---|
| `boot` · `shutdown` | `simulator.boot()` · `shutdown()` | `boot` then heals if Device Hub attached |
| `heal` | `InputSurface.heal(on:)` | restarts backboardd; running apps die |
| `tap` · `swipe` · `pinch` · `pan` · `fingers` · `press` · `type` · `key` | `gesture.execute(on: device.require(G.ability))` | one process per gesture; refused by name on a device without the role |
| `fill` | `Fill.execute(accessibility:pasteboard:input:)` | also on `baguette input`; the App only projects the `FillOutcome` |
| `input` (stdin) · the stream WebSocket | `GestureDispatcher` → the plane's input `Abilities` | many gestures; `--expected-screen` → `displays.phone.input(expected:)` |
| the Duo's 3D page | `sim.litPanelInput()` | the socket outlives a fold |
| `paste` · `clipboard …` | `Paste.execute(pasteboard:input:)` · `pasteboard` | the path around `type`'s US-ASCII limit |
| `hinge --pose` · `--angle` | `HingeCommand.parse` → `hinge.fold(to:over:)` | exit 3 when unconfirmed (`PoseDelivery`) |
| `viewpoint [--yaw --pitch --x --y --z]` | `viewpoint.place(HeadPose)` | absolute: each run is a new process; the `viewpoint` gesture moves on from the last pose |
| `orientation <value>` | `orientation.set(_:) → PoseDelivery` | on a foldable, through the hinge motor |
| `describe-ui [--x --y] [--short]` | `DescribeUI.read(from: accessibility)` | `--short` answers with the short answer, not the tree |
| `screenshot` · `stream` · `record` | `CaptureSource.bind(to:)` → `Screen` | CarPlay fails closed, never the phone instead |
| the page's WebRTC view (`POST /devices/:udid/whep`) · hang up (`DELETE …/whep/:viewer`) | `viewers.admit(offer, …)` · `viewers.hangUp(id)` | the viewer's touches ride its control WebSocket, through `GestureDispatcher` as any socket's do |
| `location set · start · walk · clear` | `location.set` · `start(route)` · `start(walk.route())` · `clear` | |
| `motion start · set · stop` | `motion.publish` · `clear` | injected |
| `network set · clear · status` | `network.apply` · `clear` · `current` | injected; `clear` reaches running apps |
| `interface appearance · contrast · text-size` | `interface` get / set | no value reads |
| `status-bar override · clear` | `statusBar.override` · `clear` | |
| `install` · `add-media` · `openurl` · `notify` | `apps.install` · `photos.add` · `apps.open(DeepLink)` · `RemoteNotification.deliver(to: notify)` | |
| `defaults write · delete · import` | `PreferenceEdit` / `PreferenceImport` `.apply(on: defaults, apps:)` | `--relaunch-if-needed` is `Relaunch.whenNeeded` |

## 3 · The laws, on the node that owns them

| Law | Owner |
|---|---|
| a device does only what it registered; asking for anything else is a refusal naming the ability and the device, never a fallback | `Abilities` |
| a device takes its gestures one at a time, in the order sent, from every connection; two devices never wait on each other | `GestureQueues` |
| an Indigo mouse message is built on the main thread — that call alone, never a whole gesture | `IndigoHIDInput` (`onMainThread`) |
| an id that no source knows is a refusal naming the id | `Devices.require(_:of:)` |
| one id names one device across every source; asking for an id two sources claim is a refusal, never a pick | `CombinedDevices` |
| an ability that drives the running screen (screen, touch, buttons, key, scroll, displays, hinge, orientation, shake, accessibility, viewpoint) is refused while the device isn't ready; the key says whether it needs one | `Device.require` (the key: `Ability.needsReady`) |
| what a device family can do is decided once, where its device is built | each family's device (`CoreSimulator`, …) |
| the list a client sees names each device's abilities, and the page shows only those | `Devices.listJSON` |
| every coordinate is in device points, with the plane's `width` / `height` beside it; the adapter divides by size, the domain never normalizes | `Point` · `Size` · `IndigoHIDInput.sendMouse` |
| a display's screen and input come from one binding, so a framebuffer never pairs with another plane's digitizer | `Display` · `DisplayBinding` |
| a HID target is a registration, never computed from a screen id; an unregistered one kills backboardd. The phone plane uses its bound panel's `0x40000000 \| screenId`, else `0x32`; CarPlay its own `1`; an Apple TV its remote's `21` and its keyboard's `100` | `IndigoHIDTouchTarget` · `DisplayTouchTarget.resolve` · `SiriRemote` · `ExternalKeyboard` |
| a headset is sent a whole head pose, never a change; the viewpoint remembers the last one the simulator confirmed (from the default view) and moves on from it, read-move-place under one lock | `HeadsetViewpoint` |
| how far a drag across a headset's screen turns or moves its camera; every mode grabs the world | `ViewpointDrag` |
| a head pose has no roll, and its pitch stays within ±89° | `HeadPose` |
| a head pose's bytes: the Indigo header, target 300, position at `0x54`, rotation `x y z w` at `0x64` | `PalomaPose` |
| a headset's touch is the wearer's gaze through the point (a pinhole of focal length 0.505 × the width, turned with the head) held where the pinch began, and a pinched hand moved as far as the finger | `HeadsetHands` · `HeadPose.gaze` |
| the hands' bytes: target 302, the left hand in the first slot and the right in the second, never touching | `PalomaHands` |
| an Apple TV is sent nothing an iPhone's input surface would: no touch, scroll or displays are registered for it | `SimulatorDevice.abilities` |
| an Apple TV's profile with no chrome takes DeviceKit's `tv` bezel around its TVOut display; a Vision Pro's (family 7) takes it around its own integrated display, DeviceKit having no headset bezel | `DeviceProfile.parsing` |
| a page definition carries a remote only for a device that lays out remote buttons, in the remote's order | `SimulatorDefinition.Remote.of(_:)` |
| a page definition states the device's screen in points (`screen.points`, from the model's profile, set per lookup); its bezel geometry is the art's pixels and never a size | `DeviceChromeAssets.screenPoints` · `LiveChromes.assets` |
| a device's input is refused, naming touch, only when it has nothing to touch, press or key | `Device.input()` |
| a read of the frontmost app asks the bridge first and runs the guest helper only when the bridge can't read it, then gives an app that shows only the status bar a moment to appear; where the helper can't run, what the bridge read is the answer; no PID outlives its query | `AXFrontmostRead` |
| `AXPFrontmost` is built for the iOS simulator and runs only in an iOS guest; another guest refuses at once | `AXPTranslatorFrontmost.runs(onRuntime:)` |
| each program run in the guest drives one Apple subsystem and serves one domain port: `CoreMotionAngle` → `Hinge`, `DeviceHubControls` → `HingeMotor`, `HIDButtons` → `DeviceKeys`, `AXPFrontmost` → the frontmost app; a serving one is kept per device and program | `InjectedPrograms` · `SimctlSpawnSession` |
| the sweep always looks where the walk can't see, and sweeps the gaps in full only when a scout finds something the walk didn't know | `AXSweep` |
| a gesture asked to describe the UI compares against the screen before it, and reports the screen only once it has held still and no old page is sliding away | `AXSettle` |
| an affordance is what can be done next on this screen: a verb, the one command that runs it (its envelope on a session), and the names it takes. An enabled text field can be filled, a slider dragged and any other enabled control tapped, wherever it is; a disabled one is listed apart | `AXAffordance` |
| a name that reached nothing answers with what this screen offers, the same way a success does, so a caller can correct itself without another read | `AXTarget.Refusal` |
| a tap by name never guesses between matches and never retries, because the app may have acted without changing its tree | `AXTarget` · `LabelTap` |
| only a text field can be filled; anything else types nothing | `AXNode.textField` |
| a fill types nothing until the field it named has focus | `Fill` |
| a fill that didn't land says Device Hub has the input when it does, and asks only after a miss | `Fill` |
| a fill answers with what can be done next, unless asked not to | `FillDispatch` |
| a fill always clears first, because an empty field reads as its placeholder | `Fill` |
| `ok` from a fill means the field shows the text, not that it was sent | `Fill` · `FillOutcome` |
| a fill retries once with paste, because entering the same text again leaves the same result; a tap never retries | `Fill` |
| a password stays off the shared pasteboard unless it can't be typed | `Fill` |
| a secure field is compared by its number of characters; other punctuation is reformatted, not different | `TextField` |
| a short read is of a screen, not a point; `x` and `y` come together | `DescribeUI` |
| a probe override may name only a known target | `DisplayTouchTarget.parseOverride` |
| a physical phone's touches go to the Universal HID service it registers for its main touchscreen, `0x101` — measured, never computed | `CoreDeviceDigitizer.mainTouchscreen` |
| a WebRTC viewer sees no picture before a keyframe: its sender asks for one when its handshake completes and whenever the browser reports a lost picture (PLI or FIR) | `WebRTCSender` |
| a viewer sends nothing before its DTLS handshake completes, and every packet after it through SRTP | `WebRTCSender` |
| one viewer, one encoder: each viewer owns its stream, and hanging up stops it | `WebRTCViewer` |
| a viewer the browser stops answering — no STUN check for 30 s — hangs up | `WebRTCSender` |
| a STUN check is answered only when it names the viewer's username fragment and is signed with its ICE password | `STUNMessage` |
| a viewer receives H.265 only when its owner asked for it (or `auto`), its offer carries Main-profile H.265 and the owner can send it; otherwise High-profile H.264 in packetization mode 1; neither → refused, never answered with another codec. Asking never refuses a viewer that can take H.264 | `CodecChoice` (read by `SessionDescription`) |
| no RTP packet carries more than 1200 bytes of payload, so it fits a 1280-byte tunnel | `H264Packetizer` |
| a viewer is found by its id until it hangs up, and only through the device it watches; an unknown id, or one asked for through another device, is a refusal naming it | `WebRTCViewers` |
| a viewer's encoder targets the lower of the delay-based and loss-based bandwidth estimates, between a floor (300 kbps) and its starting bitrate. A reported cut means that target fell, and carries the signal that limited it | `BandwidthEstimate` |
| an offer carries a congestion-control method only when it numbers its header extension 1–14 (what a one-byte header holds), will receive it (not `inactive` or `sendonly`), and asks for its feedback (`transport-cc`, `goog-remb`) on the H.264 the viewer sends or on every format (`*`) | `SessionDescription` |
| when the browser's offer carries its candidates, a viewer checks each itself (full ICE, the controlled agent) until its session is secured; with none it stays ICE-lite | `WebRTCSender` |
| with a TURN server given, each viewer offers a relayed address on it (lowest), lets the browser's addresses through, keeps it alive until it hangs up and then releases it; what comes through the relay reaches the sender as if from the peer | `RelayedDatagrams` |
| a viewer's session follows the pair the browser nominated last (USE-CANDIDATE); a check that doesn't nominate never moves it, and the browser's feedback counts by its SRTCP signature, whichever of its addresses it comes from | `WebRTCSender` |
| with a STUN server given, each viewer offers the address the server sees its socket at (server-reflexive), below its host addresses and without naming its private base; a silent server leaves the host ones | `STUNServer` |
| a resend leaves on its own stream (RTX), stamped anew for congestion control, when the browser's offer pairs a resend format with our H.264; else as it was sent | `WebRTCSender` |
| a lost packet is resent as it was sent, unless it was first sent over 1 s ago, was resent in the last 100 ms, or resends would take more than half the target bitrate | `PacketHistory` |
| with pacing on, a viewer's packets leave at 2.5 × its target bitrate as the normal rate, faster whenever the queue couldn't otherwise empty within 500 ms of its oldest packet; a small frame leaves at once | `Pacer` |
| a browser's transport-cc reports are read on one unbroken timeline, though their 24-bit reference time wraps | `FeedbackClock` |
| a retune turns one knob of the config as it stands then (`StreamConfig.Change`), so two at once both land | each `Stream` |
| a running device's input is made once and kept for every gesture posted to it, and made afresh once the device has been seen not running | `DeviceInputs` |
| a family whose listing is slow to read (a process to spawn) answers a lookup from its last listing; past 2 s it still answers at once and reads again behind; a failed read keeps the last listing — so no gesture waits on adb or devicectl | `RecentListing` |
| a screen's frames reach their consumer (an encoder, a renderer) newest first: a waiting frame is replaced, never queued; one frame is with the consumer until it says ready; a fresh frame starts `1/fps` after the last fresh one at the earliest, counted from fresh frames only; the last frame is sent again (a refresh) only when nothing is in flight or waiting | `LatestFrameRules`, carried out by `LatestFrame` |
| a still H.264 stream is refreshed every `1/fps` on a beat anchored to the clock: a late refresh doesn't push the next one back, a missed beat is skipped | `RefreshCadence` |
| a viewer's congestion control is the one asked for (`?congestion=transport-cc\|remb\|off`) when the offer can carry it, else none; with nothing asked, transport-cc if offered, else REMB if offered, else none | `CongestionChoice` |
| with no congestion control, nothing retunes the encoder: it stays where it started or where `set_bitrate` put it | `FixedBitrate` |
| a viewer retunes its encoder when the target moves by more than 10%. A decrease applies immediately. An increase waits at least a second after the last retune | `EncoderRetune` |
| a phone streams H.264, never HEVC: offered both it picks HEVC, whose pictures mosaic under motion though every packet arrives | `MediaStreamOffer` |
| a phone's frames are its screen: the stream pads the picture (1320 × 2868 in 1328 × 2896) without saying so, and it is cropped once, where it is decoded, to the size the phone reports — never by a page, a bezel or a consumer | `CleanAperture` (applied by `VTStreamDecoder`) |
| this Mac's displays are reached only when asked for — `serve --share-mac`, `list --mac`, or a display's UUID given to `--udid` — and listing them asks for no permission; only watching one asks for Screen Recording | `MacDisplays` · `DeviceKinds` |
| a Mac display's feed hands on complete pictures only, at most 4096 pixels on the long side; an unchanged one repeats the last | `MacScreen` · `DisplayCaptureSize` |
| a Mac frame fits a display only of its screen's shape, within 2%; a display shows with no frame until one is picked | `MacFrame.fits` · `MacDisplayLooks` |
| a pointer move still waiting is replaced by a newer move of its kind (a hover by a hover, a drag by a drag); anything else keeps its order and is never dropped, nor jumped by a move | `PendingGestures` (a stream socket posts moves, `GestureQueues` drains them) |
| only a screen that can put several fingers down takes `fingers` (`Hand`, the `hand` ability) — a simulator's phone or iPad, a foldable's lit panel, a phone on a tunnel; a Mac display, an Android emulator and CarPlay refuse it by name. A touch that is also a hand registers it playing that touch, never a second object | each family's `Abilities` (`register(.hand, playedBy: .touch)`) · `Abilities.input` |
| only a device with a pointer of its own takes a hover (`Pointer`, the `pointer` ability) — a Mac display; it streams without its pointer, and a page draws the pointer and sends hovers for any device that can `pointer`, no other check | each family's `Abilities` · `ScreenCaptureKitFeed` · the page's `mountPointer` |
| a shared display is the viewer's shape — its points × the room, drawn at 2×, the long side ≤ 4096 px — made again in a new shape when the viewer turns, under the same id; main gives the previous main back, before it goes | `SharedScreenShape` · `ScreenShares` |
| the Mac's pointer shape is read only by a process whose run loop runs, while anyone views a Mac display; each shape is known by an id that follows from its image, fetched once | `PointerShapes` · `PointerShape` |
| a display baguette made is captured at the pixels it made it with, never as a long-running process reads it | `MacScreen` |
| a gesture on a Mac display lands at the same fraction of where it sits on the desktop; a key's modifiers are held around it and released in reverse; a second finger sends nothing | `DisplayEvents` |
| a phone keeps streaming only while it hears back: a report each second, an ack per picture, a control packet every 50 ms, a keyframe request every 300 ms while one is wanted | `ReceiverFeedback` |
| a phone's accessibility service serves one session at a time; reads of one phone share the one in flight, never open a second | `SharedRead` |
| a phone's tree takes its screen from the app at its root, which fills it | `AXNode.onItsAppsScreen` |
| the external digitizer is never released | `InputTeardown.forPlane` |
| an unknown edge, modifier or phase is an error, never a fallback | `Field` · `Keystroke.parseModifiers` |
| `type` / `key` are US-layout printable ASCII; anything else fails to parse and goes through `paste` | `KeyboardKey.decompose` · `TypeText.parse` |
| a typed key is held 30 ms, because a burst needs it short; a single key press keeps its own hold | `TypeText` |
| `siri` is not a button: every known path crashes backboardd | every `ButtonLayout` (left out on purpose) |
| a press of a button the device doesn't lay out is refused by name before it reaches the device | `ButtonLayout.button(named:)` (asked by `Press`) |
| a press is held 100 ms when no duration is asked, and never under 20 ms | `Hold` |
| a bezel cap is drawn only for a button the device lays out | `SimulatorDefinition.compose(…, buttons:)` |
| no hinge reading means as booted: folded, the cover | `Hinge.litPanel` |
| 90° or more lights the unfolded panel | `HingeAngle.litPanel` |
| everything on the phone plane follows the lit panel; a socket that outlives a fold asks per gesture, and a touch stays on the digitizer it went down on until it lifts | `Displays.phone` · `LitPanelInput` |
| a foldable's keys — volume, power, action, and keyboard keys — go to the guest's buttons service, not Indigo | `FoldableInput` → `DeviceKeys` |
| a pose move that timed out is *unconfirmed*, not rejected: it may have landed | `PoseDelivery` |
| re-observe the screen before a `down` and a `move`, never before an `up` | `InputScreenGuard` |
| the external plane never falls back to a phone-sized surface; CarPlay never streams the phone | `FramebufferSurfacePick` · `CaptureSource.bind` |
| CarPlay is never enabled implicitly when `--require-existing-display` asks | `CaptureSource` |
| a car's screen is its housing's: `CarScreen.standard` (1280×720) with none, the housing model's car screen with one; a car describes that screen to the phone, never stretched or cropped | `PhoneCars` · `CarDescription` |
| only choosing a housing changes the car's screen — the car reattaches once at the new screen, and every viewer follows it; a stream, a still or a gesture shows the car as it is and never changes its screen | `PhoneCars` · `ReceiverCarPlay` · `SharedScreen.restart` |
| a housing can be chosen only where the car takes its screen; a car whose screen is its own refuses one by name | `CarPlay.takes` |
| CarPlay shown in a housing's 3D model needs the car to be in that housing; otherwise it is refused by name, never shown on the wrong screen | `Device.screenTexture(for:)` |
| a car whose screen is its own (a simulator's TVOut, Apple's CarPlay Simulator window) takes only the standard car screen and refuses any other by name | `CarPlay.attach(screen:)` |
| a car screen a phone can be told about has a touch-report size, a real width, and an inset that leaves a screen inside it | `CarScreen.isDescribable` |
| a 3D model shows the plane it names: the device's own screen, or CarPlay for a model with a car screen (its pixels the texture size); the 3D stage, `render-3d.png` and `render-3d --device` all capture that plane | `DeviceModelDefinition.carScreen` · `CaptureSource.of` |
| what feeds a model's screen texture is the device's to say: a foldable model's two panels (touches on the lit one), the car for a model that shows CarPlay, else its own screen; `Server` only wires it to renderers | `Device.screenTexture(for:)` |
| a still waits for the car's dashboard to be drawn; a live screen texture shows it arriving | `Device.screen3D` · `CaptureSource.screen(on:)` |
| a viewer watching CarPlay goes on to the new car when the car is replaced (another screen asked for, or reattached) | `ReceiverCarPlay` · `SharedScreen.restart` |
| a model asked for by id is that model or a refusal, never the device's own instead | `Device.model3D(choosing:in:)` |
| a model that shows CarPlay is a housing for the car, never a device's own model: the phone's model choices leave it out, and the CarPlay pane offers it only where the car takes its screen | `Device.modelChoices` · `Device.carPlayModels` |
| a simulator's CarPlay car is its TVOut screen, never the screen typed CarPlay | `TVOutCar.among` |
| attaching a simulator's car describes it before TVOut is plugged in, starts the session after, and withdraws the description once the dashboard shows; it never kills the CarPlay app or ends a session | `TVOutCarAttachment` |
| a phone's car is the CarPlay Simulator window titled for that phone, never another phone's | `CarPlaySimulatorCar.pick` |
| a finger on a phone's CarPlay lands on the car's window, mapped against its frame now | `CarPlaySimulatorDigitizer` |
| attaching a phone's car opens CarPlay Simulator, waits for that phone's window, and connects its CarPlay session with the car's own connect button; it never taps inside CarPlay for the user | `PhoneCarPlay` |
| Device Hub can shadow the input surface; healing restarts backboardd and kills running apps | `InputSurface` · `DeviceHubAttachment` |
| an injected capability reaches only apps launched after arming; `DYLD_INSERT_LIBRARIES` is shared, so arming is read-modify-write by dylib name | `Motion` · `Network` · `InjectedDylibs` |
| injected dylibs install under per-hash paths, so dyld never serves a stale page | `InjectedDylibLocation` |
| network conditioning is per simulator; `clear` reaches running apps | `Network` |
| `unknown` and `unsupported` are answers, not errors | `InterfaceReading` · `ContentSize` |
| a write to a running app's settings may not be seen: `whenNeeded` relaunches only for keys it doesn't watch, and relaunches when it can't say | `Relaunch` · `PreferenceEdit` |
| a preference's type is never coerced; a suite name can't smuggle a path or a flag | `PreferenceValue` · `PreferenceSuite` |
| a push payload is an object with `aps`, at most 4096 bytes; an explicit bundle id beats the payload's | `RemoteNotification` |
| an `http(s)` link opens in Safari, a custom scheme in its app | `DeepLink` |
| a coordinate out of range never constructs; a route needs two points; a bearing wraps onto 0–360 | `Coordinate` · `LocationRoute` · `Bearing` |
| a bezel is found by device type, never by UDID | `Chromes` |
| one virtual camera owner per server; a source is only ever downscaled | `CameraSessions` · `ScaleToFit` |
| a plugin route not in the table is denied; grants are per invocation | `PluginRoute` · `PluginGrants` |
| a bakery installs only its pinned commit | `BakeryUpdate` |

## 4 · What is deliberately NOT in the tree

| Absent | Why |
|---|---|
| `XxxPort` · `XxxService` · `XxxManager` · `XxxRepository` | pattern labels, not roles ([AGENTS.md](../AGENTS.md#naming-the-abstractions)) |
| a subclass or `if name == "iPhone Duo"` per device | what differs is data: the profile's panels, the chrome, the 3D model. A foldable is a device whose `Chromes` lists two panels |
| a `--display inner` / `--panel` on gestures | the hinge picks the lit panel; folding is how you choose it |
| a HID target from `IndigoHIDTargetForScreen` or any arithmetic | a trap: only registrations are safe |
| normalized coordinates in the domain | device points end to end; the adapter normalizes |
| a `siri` button | it crashes backboardd |
| a method per ability on `Device`, or a protocol per ability (`Device & Locatable`) | abilities are data in an `Abilities`; Mockable can't generate inherited requirements, and the page needs them as a list ([devices](features/devices/design.md)) |
| a branch on a device's kind above Infrastructure | a family registers what it can do; nobody else asks what it is |
| a ViewModel, or rules in the page's JS | the page is a dumb sender; `KeyboardKey.from(wireCode:)` resolves keys in Swift |
| a second input hierarchy for tests | `IndigoHIDInput` is the simulator's only adapter; tests mock the role they test (`MockTouch`, `MockKey`, …) |
| a role that answers `false` for what its device can't do | the device doesn't register it; a car's screen has `Touch` and no `Hand` |
| one protocol for every input role (an 8-method `Input`) | `Touch`, `Hand`, `Key`, `Scroll`, and a `ButtonLayout` of buttons; a simulator's `HID` is touch, key and scroll together, and its surface is a `Hand` too |
| a role that presses buttons by name, or a closed enum of every device's buttons | a device lays out its own `Button`s, and each presses itself |

## 5 · The contexts

Each is a **fence**: inside it every word has one meaning, and its laws have
one owner. Across a fence only a reference passes (an id, a value of the
shared kernel) — never another context's aggregate, its storage or its
adapter. A device's own contexts — what it is, how it looks, what it can do
— are the module `BaguetteDevice` (`Sources/Device/`, an ability's roles and
values under `Abilities/<ability>/`, the Mac's side of each in its `Internal/`). What
only one family does lives in `Sources/Devices/<Family>/` (`Simulator/`, `iPhone/`,
`CompanionPhone/`), its private-API adapters in `Internal/`, sorted by these
context names; plugins in `Sources/Plugins/`; the ways in are `Sources/Commands/`
and `Sources/Server/`. `Tests/BaguetteTests/` mirrors `Sources/`
([devices](features/devices/design.md#6--the-tree--outside-in-split-by-what-it-talks-to)).

| Context | Owns the question | Its root |
|---|---|---|
| **Common** (shared kernel) | *in what units?* | ◇ `Point` `Size` `Rect` `GesturePhase` `HIDUsage` `DeviceEdge` |
| **Device** (core) | *which devices are there, and what can each do?* | ◆ `Devices` → `Device` · ◇ `Abilities` `DeviceKind` `DeviceState` |
| **Simulator** | *what is a simulator made of?* | ◆ `Simulators` → `Simulator` → `Displays` · `InputSurface` · `SimulatorInjection` |
| **Screen** | *which framebuffer is this plane, which panel is it?* | ◆ `Screen` · ◇ `DisplayBinding` `ConnectedScreens` `IntegratedPanel` |
| **Input** (core) | *how does a gesture reach the device?* | ◆ `Touch` · `Hand` · `Button` · `Key` · `Scroll` · `DeviceKeys` · ◇ `Gesture` `ButtonLayout` `Placement` `Hold` `Press` |
| **Viewpoint** | *where does a headset's wearer stand and look?* | ◆ `Viewpoint` · ◇ `HeadPose` `GazeRay` `ViewpointMove` `ViewpointDrag` |
| **Hinge** | *how far open is the fold?* | ◆ `Hinge` · `HingeMotor` · ◇ `HingeAngle` `HingeCommand` |
| **Orientation** | *which way is it turned?* | ◆ `Orientation` |
| **Accessibility** | *what is on screen?* | ◆ `Accessibility` · ◇ `AXNode` `AXScreen` |
| **Chrome** · **Render** · **Capture** | *what does the device look like, and how is it framed?* | ◆ `Chromes` (DeviceKit's, then `MacFrames`) · `DeviceModels` · ◇ `CaptureSize` `MacFrame` |
| **Stream** · **Recording** | *how do frames leave?* | ◆ `Stream` · `Reel` · `WebRTCViewers` → `WebRTCViewer` · ◇ `EncoderRetune` (when the encoder follows a viewer's target) |
| **WebRTCKit** (`Sources/WebRTCKit`, its own module; depends on nothing of baguette's) | *how does a stream reach a browser over WebRTC?* | ◆ `WebRTCSender` (one browser's session: `EncodedFrame` in, `SenderEvents` out — keyframe needed, the bitrate the link can take, hung up) · ◇ `SessionDescription` `ICECredentials` `MediaPorts` (signaling) · `STUNMessage` `Datagrams` `Handshake` `SRTPContext` (transport) · `RTPPacket` `H264Packetizer` `Pacer` `RTCPFeedback` (media; `RTPPacket` shared with CoreDevice) · `CongestionControl` `BandwidthEstimate` `TransportWideControl` (congestion) |
| **Location** · **Motion** · **Network** · **Interface** · **StatusBar** · **Shake** · **Camera** | *what conditions does the app run under?* | one ◆ role each |
| **Apps** · **Defaults** · **Pasteboard** · **Photos** | *which apps, and what data?* | one ◆ role each |
| **Logs** | *what is the device saying?* | ◆ `LogStream` · `Subprocess` |
| **Plugin** · **Bakery** | *what extends the page?* | ◆ `Plugins` · `Checkout` |
| **Companion** | *a physical phone's twin, through the companion app* | ◆ `CompanionPhones` · `CompanionDevices` (its source of `Devices`) |
| **Mac** | *what is this Mac's display, and how is it watched, driven and shared?* | ◇ `MacDisplayInfo` `DisplayCaptureSize` `DisplayEvents` `HostEvent` `SharedScreenShape` `ShareRequest` · ◆ `DisplayFeed` `HostEvents` `ScreenShares` `VirtualDisplays` `DisplayArrangement` · `MacDisplays` (its source of `Devices`) |
| **CoreDevice** | *what is a phone on a cable, and how do its services talk?* | ◇ `PhysicalPhone` · `MediaStreamOffer` `ReceiverFeedback` `VideoDepacketizer` (its screen; `RTPPacket` is WebRTCKit's) · `ServiceDirectory` `XPCObject` `HTTP2Frame` `DTXMessage` `AXTreeDump` (its services) · `CoreDevicePhones` (its source of `Devices`, Infrastructure) · `CarPlaySimulatorCar` `HostWindow` `MouseEvent` (its CarPlay, Apple's CarPlay Simulator as the car) |

### Native physical-phone CarPlay

The iPhone family owns the accessory link, authentication and receiving session.
`ReceiverCarPlay` plays the existing `CarPlay` ability; its display feeds the
existing screen and gesture pipeline. Commands and Server neither construct
protocol messages nor read identity keys. A receiver is bound to an explicit
phone UDID; another phone cannot satisfy its attachment. `AccessoryIdentity`
chooses a custom identity directory when supplied, otherwise the build's
bundled identity. The host only resolves resources and reads bytes; identity
files stay out of source control and are never downloaded or printed at runtime. Native selection is
explicit. Native USB video, tap and swipe have been verified on a physical
iPhone 13 Pro Max. Audio and wireless bootstrap remain future work.

## 6 · Where the code is still behind

The tree and laws above are the design; where the code disagrees, the code
moves, one change at a time.

| Node | The code today | Moves to |
|---|---|---|
| `Devices` | every command asks `Devices` for the ability it needs, and each role is bound to its device when registered; the `/simulators/…` routes still read `Simulators`, and `/devices/:udid/…` has only the device page, its stream and `screenshot` | every command and route through `devices.require(ability, of: id)` ([devices](features/devices/design.md)) |
| `Device.abilities` | `Simulator` declares 21 role factories every device would have to fake | registrations in `CoreSimulator`'s `Abilities` |
| `CompanionPhones` | the twin has its own `Devices` / `Device` (`capabilities: [String]`) and copies of the per-device routes | one source of `Devices`, one route tree |
| "no reading means folded" | written out as `angle()?.litPanel ?? .primary` at four call sites | `Hinge.litPanel` everywhere (#124); `Server.hingeJSON` keeps one read for both the degrees and the panel |
| "is this device a foldable" | answered three ways: `chromes.panels(…).contains(.secondary)`, `IntegratedPanels.several(in:)`, `observed.multiplePanels` | one question, one owner |
| the phone plane's target | picked by `DisplayTouchTarget.resolve` in `SimulatorKitDisplay.input()`, inline in `input(expected:)` | `DisplayTouchTarget.resolve` for both, and one place deciding `FoldableInput` |
| `Display.input()`'s doc | says the target is "derived from `connectedScreenId`, never a hard-coded CarPlay constant" | the registration law above (CarPlay is the constant `1`) |
| `IntegratedPanel` on the wire | `"primary"` / `"secondary"` spelled in `DeviceFrame` and twice in `Server` | one wire name on the value |
| `FoldableInput` | calls `log(…)` from the App layer | Domain logs nothing; the failure is its `Bool` |
| `LabelTap` · `ThenDescribe` | hold a law and assemble JSON in the App | a Domain value answers, and the App only projects it, as `Fill` does |
| the car's housing | each stream tells the car its screen — `CaptureSource.carScreen` (flat asks for the standard one, a HomeView stream for its own), the last stream to connect wins — and the page remembers the pick in its own storage (`CarPlayHousing`) | `housing` on `CarPlayPreference`, set by `POST …/carplay-receiver {"housing"}`; `PhoneCars` owns the screen; streams carry no car screen; the page renders what the car reports ([carplay design](features/carplay/design.md#the-cars-housing)) |
| `CaptureSource.bind(to: Simulator)` | a second copy of `bind(to: any Device)`, used only by tests; it attaches with no car screen | the one `bind(to: any Device)` |

## 7 · Open

- ~~**Who owns "IndigoHID runs on the MainActor"?**~~ `IndigoHIDInput`: it
  builds each mouse message on the main thread (`onMainThread`), that call
  alone; gestures run on their device's `GestureQueues` lane. Settled when
  the server's `MainActor` hop held every simulator's gestures behind one
  drag.
- **argv in the Domain.** `LogFilter.argv`, `Coordinate.argument`,
  `PreferenceSuite.containerArguments` and friends are values that build a
  subprocess's arguments. Pure and tested — but is that business or technique?
- **An offline render's default pose.** `DeviceSceneDescription` takes a missing
  `--hinge-degrees` as 180° (flat). That is a picture's pose, not the device's
  hinge, so the folded rule doesn't apply — the doc should say so.
- **A phone held sideways.** Its accessibility frames come in the app's own
  points and its tree takes a portrait screen, so `tap --label` on a phone in
  landscape would place the touch wrong. The phone reports its orientation
  (`devicectl device info displays`); which node takes it is open.
- **Hinge ↔ Orientation.** `Hinge` uses `DeviceOrientation`; `Orientation`
  answers `PoseDelivery`. One should own the vocabulary.

### A physical phone chooses its car

`PhoneCars` owns the selected CarPlay receiver and delegates the existing
CarPlay ability to it. Selection is remembered per phone through
`CarPreferences`. Switching disconnects the previous car before replacing it;
the browser closes its old stream first. Commands and Server never construct
receivers. Simulator CarPlay has no receiver selector.
