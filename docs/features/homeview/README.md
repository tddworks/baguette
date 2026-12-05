---
description: Show a physical iPhone's CarPlay inside a 3D HomeView in the serve page's CarPlay pane, or render it to PNG. The phone draws CarPlay at HomeView's own square 1088×1088 screen. Use for a desk-display demo of CarPlay.
---

# HomeView

A HomeView is a model that shows **CarPlay**: in the CarPlay pane the server
renders the car's screen live on Apple's HomeView model. Choosing it gives the
car HomeView's screen —
1088×1088 pixels, 125 mm wide, a 44 px safe inset clear of the rounded
corners — and the phone draws CarPlay at exactly that size, so the picture
maps onto the glass 1:1. It is never the iPhone's own 3D model.
Every flag: [commands.md#baguette-render-3d](../../commands.md#baguette-render-3d).

It needs Baguette's own CarPlay receiver on a physical iPhone
([CarPlay](../carplay/README.md)): only that car can tell the phone it has
a square screen.

## Quick start

On the `serve` page of a cabled iPhone whose CarPlay uses **Baguette · USB**
(the CarPlay card on the screens rail), open the CarPlay pane and pick
**HomeView** on its label — "CarPlay [Standard | HomeView]". The car restarts
at HomeView's screen and the pane shows it on the HomeView; drag the body to
turn it, touch the screen to use CarPlay. The car keeps the screen — for every
viewer, tab and the CLI — until **Standard** is chosen.

From the CLI:

```bash
baguette render-3d --udid <UDID> --device homeview --output homeview.png
```

## HTTP / WebSocket

`GET /devices/:udid/carplay-receiver` says which model's screen the car has
(`null`: the standard one) and lists the models whose screen it takes — empty
when the car's screen is its own. `POST` with `{"screen": id | null}` chooses:

```json
{"receiver":"native","receivers":["native","simulator"],
 "screen":"homeview","screens":[{"id":"homeview","displayName":"HomeView"}]}
```

While the car has HomeView's screen, the pane streams the device's live 3D
socket with it as `model`, and the PNG render takes it too — refused otherwise:

```http
GET  /devices/:udid/stream.3d.mjpeg?model=homeview&rotation=0,0,0
POST /devices/:udid/render-3d.png   {"model":"homeview"}
```

`render-3d.png` answers with an HTTP status:

| Status | Meaning |
|--------|---------|
| `404` | Unknown udid, or no `homeview` model installed |
| `422` | The device has no CarPlay, its car doesn't have HomeView's screen, or its car's screen is its own (a simulator, Apple's CarPlay Simulator) |

The 3D socket upgrades first, so it refuses the same cases with a message,
then closes:

```json
{"ok":false,"error":"CarPlay has another screen — choose the 1088×1088 screen for the car first"}
```

A HomeView socket already open shows nothing new while another viewer has
switched the car to the standard screen, never the wrong picture.

## Gotchas

- **Not on a simulator.** A simulator's car is its TVOut screen, which takes
  only TV modes (640×480 … 3840×2160), never a square; Apple's CarPlay
  Simulator window is a fixed shape too. Neither offers HomeView.
- **One car per phone.** Choosing HomeView's screen restarts the phone's
  CarPlay at 1088×1088 for everyone watching; the flat pane then shows the
  square picture until **Standard** is chosen.
- **Fixed corner inset.** CarPlay keeps its controls 44 px inside the
  rounded corners; the wallpaper still fills them. Per-iOS corner learning
  is not implemented.

## See also

- [3D models](../3d-rendering/models.md#a-model-that-shows-carplay) — the `carScreen` key that makes a model show CarPlay
- [CarPlay](../carplay/README.md) · [3D rendering](../3d-rendering/README.md)
