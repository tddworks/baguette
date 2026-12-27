---
description: The JSON gesture wire shared by `baguette input` (stdin), `POST /devices/<UDID>/input` and the stream WebSocket — envelopes, acks, stream control and coordinates. Read when writing a host plugin or a page that drives a simulator.
---

# Wire protocol

One JSON object per line (stdin) or per text message (WebSocket), always keyed by `"type"`. The same gesture envelopes reach the simulator from three places:

| Entry point | Transport | Reply |
|---|---|---|
| `baguette input --udid <UDID>` | newline-delimited JSON on stdin | one ack line on stdout per input line |
| `POST /devices/<UDID>/input` (or `/simulators/…`) | one envelope as the request body | the ack as the response body |
| `WS /simulators/<UDID>/stream` ([serve.md](serve.md)) | one text message per envelope | gestures: none; `paste` / `copy` / `describe_ui`: a typed `*_result` frame |

Keep one `baguette input` process per device alive rather than spawning one per gesture: startup costs about a second, and the first gesture pays the HID warm-up.

## Acks and errors

```json
{"ok":true}
{"ok":false,"error":"missing field: width"}
```

A malformed line answers `invalid JSON`; a missing field `missing field: <name>`; a bad value `invalid <field>: expected …`; an unregistered `type` `unknown kind: <type>`. `ok:true` means the message was sent, not that anything on screen reacted — see [device-hub](features/device-hub/README.md) for the Xcode 27 case where every gesture acks and lands nowhere.

## Coordinates

Every `x` / `y` / `startX` / `startY` / `endX` / `endY` / `x1` / `y1` / `x2` / `y2` / `cx` / `cy` is in **device points**, the same units as the `width` and `height` carried in the same envelope. Positional gestures (`tap`, `swipe`, `touch1-*`, `touch2-*`, `pinch`, `pan`) require `width` and `height`; the rest don't take them.

- Take `width` / `height` from `baguette describe-ui --udid <UDID>`'s outer `screen.width` / `screen.height`. They are native panel points in the framebuffer's unrotated axes and are per device: 438×954 is iPhone 17 Pro Max only. The application root `frame` can be partial and must not supply gesture dimensions. A page has the same numbers as `definition.json`'s `screen.points`; its `screen.rect` is the bezel art's pixels, not points (see [baguette-sdk](features/baguette-sdk/README.md#two-units-points-and-bezel-art)).
- `input --expected-screen` accepts the complete observed `screen` JSON (including `target`) and pins coordinate input to that observation. A changed target rejects `down` and `move`; `up` still releases on the original binding. See [observed input](features/accessibility/README.md#workflow-find-it-then-tap-it).
- AX frames already share the HID axes. `screen.orientation` reports the observed rotation; do not rotate AX coordinates a second time. A visually rotated preview must inverse-map pointer positions before sending them.
- The wire is **not normalized**. The centre of a 438×954 screen is `x:219, y:478`; `x:0.5, y:0.5` taps the top-left corner.
- Points, not pixels: pixels on a 3× device overshoot by 3×.

A tap that lands in the wrong place is almost always the wrong device's `width`/`height`, pixels instead of points, or a tap sent during a launch animation.

## Gestures

Every gesture in `GestureRegistry.standard`, one example each. Durations are seconds.

### `tap`

```json
{"type":"tap","x":219,"y":478,"width":438,"height":954,"duration":0.05}
```

`duration` defaults to `0.05`. Optional `edge` (`left` / `top` / `right` / `bottom`) builds the same message a streamed touch in that edge band sends; an unknown value is an error, not an interior tap. There is no `double-tap` envelope — send two `touch1-down`/`touch1-up` pairs on one connection, see [double-tap](features/double-tap/README.md).


Name the element instead of giving coordinates on `baguette input`: `{"type":"tap","label":"Search flights"}`. It takes a name from `affordances`, part of a label, or an identifier, and waits up to 5 s for the element to appear and be enabled. It presses through accessibility, so it needs no point on screen; if it can't find the element, it touches instead and the ack adds `"used":"touch"`. `"touch":true` asks for a real touch, and refuses what's off screen. The ack adds `tapped`. A wrong, ambiguous or disabled name taps nothing, and answers with `error` and, where it helps, `visible` or `matches`. A tap that changes nothing is never retried, because the app may have acted anyway.

### `swipe`

```json
{"type":"swipe","startX":219,"startY":760,"endX":219,"endY":190,"width":438,"height":954,"duration":0.3}
```

`duration` (default `0.25`) is end to end; the server interpolates the moves.

### `touch1-down` / `touch1-move` / `touch1-up`

```json
{"type":"touch1-down","x":219,"y":950,"width":438,"height":954,"edge":"bottom"}
```

One streamed finger, for drags driven by a UI loop. Pair every `down` with an `up`; `move` is optional, typically ~60 Hz. `edge` flags the chain as a system gesture: `bottom` drives the home indicator (Home / App Switcher with live preview), `top` the Lock Screen (left) or Notification Center (right) pull-down. Omit it for interior touches. See [touches](features/touches/README.md).

### `touch2-down` / `touch2-move` / `touch2-up`

```json
{"type":"touch2-move","x1":150,"y1":478,"x2":288,"y2":478,"width":438,"height":954}
```

Two streamed fingers — the path for live pinch, rotate and two-finger pan.

### `pinch`

```json
{"type":"pinch","cx":219,"cy":478,"startSpread":60,"endSpread":240,"width":438,"height":954,"duration":0.6}
```

One-shot. `cx`/`cy` is the centre; spreads are finger separation in points (growing = zoom in). The server interpolates 10 two-finger steps.

### `pan`

```json
{"type":"pan","x1":175,"y1":478,"x2":263,"y2":478,"dx":0,"dy":200,"width":438,"height":954,"duration":0.5}
```

One-shot: both fingers move by `(dx, dy)` points. For apps that ignore one-finger pans (Maps).

### `fingers`

```json
{"type":"fingers","from":[{"x":170,"y":650},{"x":220,"y":640},{"x":270,"y":650}],"to":[{"x":170,"y":420},{"x":220,"y":410},{"x":270,"y":420}],"width":440,"height":956,"duration":0.4}
```

One-shot: one to five fingers down at `from`, moved together to `to` (one point each, in order), lifted there; `duration` defaults to `0.5`. The gestures an app reads by how many fingers are down: a three-finger swipe, a four-finger spread or pinch. On an iOS simulator it is one digitizer touch with a finger per point, each its own identity from down to up, paced as a swipe. Real iPhones and foldables take it too. A device without a hand — a Mac display, an Android emulator, CarPlay — refuses it by name: `{"ok":false,"error":"<device> can't do hand"}`. → [touches](features/touches/README.md#several-fingers)

### `hover`

```json
{"type":"hover","x":120,"y":300,"width":603,"height":1311}
```

The pointer moves with no button down. Only a device with a pointer of its own
takes it (a Mac display, the `pointer` ability); a newer hover replaces one still
waiting. → [mac-screen](features/mac-screen/README.md#input)

### `scroll`

```json
{"type":"scroll","deltaX":0,"deltaY":-50}
```

Negative `deltaY` scrolls content up, as on macOS. Both deltas default to `0`.
An iOS simulator on iOS 27 or later refuses it (`can't do scroll`): swipe instead.

### `button`

```json
{"type":"button","button":"action","duration":1.0}
```

`button` names one of the device's own buttons. On an iPhone or iPad: `power`, `volume-up`, `volume-down`, `action`, and the toolbar's `home`, `lock`, `software-keyboard`, `app-switcher`, `swipe-to-app-switcher`, `swipe-to-home`, `pull-down-to-lock-screen`, `pull-down-to-notification-center`; on Apple Watch `digital-crown`, `side-button`, `left-side-button` with the same toolbar; on Android `power`, `volume-up`, `volume-down`, `home`, `back`, `app-switcher`, `lock`; on Apple TV its Siri Remote's `home`, `back`, `select`, `up`, `down`, `left`, `right`, `play-pause`. A button the device doesn't have is refused by name: `{"ok":false,"error":"<device> can't do <button>"}`. `duration` holds the button (`0` = short press). `software-keyboard` toggles the on-screen keyboard for a focused text field. See [buttons](features/buttons/README.md).

### `viewpoint`

```json
{"type":"viewpoint","move":"orbit","dx":40,"dy":-12,"width":2732,"height":2048}
{"type":"viewpoint","move":"reset"}
```

A Vision Pro's camera, as Device Hub's Free Look, Pan, Orbit and Dolly move it: `move` is `look`, `pan`, `orbit` or `dolly`, and `dx` / `dy` are the device points dragged since the last message. Every mode grabs the world. `reset` returns to the default view and takes nothing else. Any other device refuses it: `can't do viewpoint`. See [vision-pro](features/vision-pro/README.md#move-the-camera).

### `key`

```json
{"type":"key","code":"KeyA","modifiers":["shift"],"duration":0.2}
```

`code` is a W3C `KeyboardEvent.code` (letters, digits, `Enter`, `Escape`, `Backspace`, `Tab`, `Space`, arrows, US punctuation); `modifiers` from `shift`, `control`, `option`, `command`. See [keyboard](features/keyboard/README.md).

### `type`

```json
{"type":"type","text":"hello world"}
```

Printable US-ASCII only; anything else fails the parse rather than dropping mid-string. Use `paste` for other text.

## Stream control

Accepted on the stream WebSocket alongside gestures; not by `baguette input`, which has no stream.

```json
{"type":"set_bitrate","bps":4000000}
{"type":"set_fps","fps":30}
{"type":"set_scale","scale":2}
{"type":"force_idr"}
{"type":"snapshot"}
```

`set_scale` is an integer divisor (1 = full, 2 = half). `force_idr` asks for a keyframe now, `snapshot` for one snapshot frame. None of them reply.

`baguette stream` reads the same five commands on stdin, but keyed by **`"cmd"`**, not `"type"`: `{"cmd":"set_fps","fps":30}`.

## Messages owned by a feature

These ride the same channels but belong to one feature; their shapes and replies live in that feature's doc.

| Message | Channel | Owner |
|---|---|---|
| `paste`, `copy` → `paste_result`, `copy_result` | stdin, stream WS | [paste](features/paste/README.md) |
| `describe_ui` → `describe_ui_result`. On stdin, `"short":true` answers without `tree` and `x` needs `y`; the stream WS always answers `tree`, and reads the whole screen unless both `x` and `y` are given | `baguette input` stdin, stream WS | [accessibility](features/accessibility/README.md) |
| `fill` → `{"ok","filled","value","affordances","text","values"}`; `"then_describe_ui":false` answers without what's next | `baguette input` stdin | [fill](features/fill/README.md) |
| `"then_describe_ui":true` on a gesture → `{"ok","changed","affordances","disabled","text","values"}` | `baguette input` stdin | [accessibility](features/accessibility/README.md#see-what-a-tap-did) |
| `hinge` (server → page, foldables only) | stream WS | [hinge](features/hinge/README.md) |
| `set_3d_camera`, `screen_quad`, atomic `frameMetadata=1` | `stream.3d.*` WS | [3d-rendering](features/3d-rendering/README.md) |
| `log_started`, `log`, `log_stopped`, `stop` | logs WS | [logs](features/logs/README.md) |
| `camera_list`, `camera_start`, `camera_stop`, `camera_set_flags`, `camera_devices`, `camera_state` | camera WS | [camera](features/camera/README.md) |
| companion `hello` / `format` | `/devices/…` WS | [device-twin](features/device-twin/README.md) |

## Known limits

- **`siri`** is no device's button: every known Indigo path crashes `backboardd`, so it is refused before it reaches the simulator.
- **`key` / `type`** cover US-ASCII only; no IME, dead keys or emoji. Use `paste`.
- **Pinch needs two fingers.** `touch1-*` routes correctly but `UIPinchGestureRecognizer` treats it as a pan; use `touch2-*` or `pinch`.
- **Xcode 27's Device Hub** can leave every gesture acking `ok` while landing nowhere. `baguette boot` repairs it; otherwise run `baguette heal`. See [device-hub](features/device-hub/README.md).
- **CarPlay**: `baguette input --display carplay` and `?display=carplay` on the stream socket target the CarPlay plane. See [carplay](features/carplay/README.md).
