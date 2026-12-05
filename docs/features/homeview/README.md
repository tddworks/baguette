---
description: Show a physical iPhone's CarPlay inside a 3D HomeView in the serve page's CarPlay pane, or render it to PNG. The phone draws CarPlay at HomeView's own square 1088×1088 screen. Use for a desk-display demo of CarPlay.
---

# HomeView

A HomeView is a housing for **CarPlay**: in the CarPlay pane it takes the
place of the flat head unit, and the server renders the car's screen live on
Apple's HomeView model. Choosing it asks the car for HomeView's screen —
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
**HomeView** on its label — "CarPlay [Head unit | HomeView]". The pane restarts with the
car's screen on the HomeView; taps land on CarPlay through it. The choice is
remembered per device; **Head unit** goes back.

From the CLI:

```bash
baguette render-3d --udid <UDID> --device homeview --output homeview.png
```

## HTTP / WebSocket

`GET /devices/:udid/carplay-receiver` lists the housings the car takes
beside its receivers — empty when the car's screen is its own:

```json
{"receiver":"native","receivers":["native","simulator"],
 "housings":[{"id":"homeview","displayName":"HomeView"}]}
```

The pane streams the device's live 3D socket with the housing as `model`;
the PNG render takes it too:

```http
GET  /devices/:udid/stream.3d.mjpeg?model=homeview&rotation=0,0,0
POST /devices/:udid/render-3d.png   {"model":"homeview"}
```

| Status | Meaning |
|--------|---------|
| `404` | Unknown udid, or no `homeview` model installed |
| `422` | The device has no CarPlay, or its car's screen is its own (a simulator, Apple's CarPlay Simulator) |

## Gotchas

- **Not on a simulator.** A simulator's car is its TVOut screen, which takes
  only TV modes (640×480 … 3840×2160), never a square; Apple's CarPlay
  Simulator window is a fixed shape too. Neither offers HomeView.
- **One car per phone.** Choosing HomeView restarts the phone's CarPlay
  session at 1088×1088; anything already watching CarPlay moves to the new car.
- **Fixed corner inset.** CarPlay keeps its controls 44 px inside the
  rounded corners; the wallpaper still fills them. Per-iOS corner learning
  is not implemented.

## See also

- [3D models](../3d-rendering/models.md#a-model-that-shows-carplay) — the `carScreen` key that makes a model a CarPlay housing
- [CarPlay](../carplay/README.md) · [3D rendering](../3d-rendering/README.md)
