---
description: Grant, revoke or reset an app's access to photos, the camera, microphone, contacts, location and more on a simulator, without its prompts. Use to test first launch, a denied permission, or to skip prompts in a UI test.
---

# App permissions

Put an app's permissions in a known state before a test, without tapping
through its prompts or Settings. Every flag:
[commands.md#baguette-privacy](../../commands.md#baguette-privacy).

## Quick start

```bash
baguette privacy grant  --udid <UDID> --bundle-id com.example.app --service photos
baguette privacy revoke --udid <UDID> --bundle-id com.example.app --service photos
baguette privacy reset  --udid <UDID> --bundle-id com.example.app --service photos
# {"action":"reset","bundleId":"com.example.app","ok":true,"service":"photos"}
```

| Verb | The app then |
|---|---|
| `grant` | has access, and never asks |
| `revoke` | is denied, as if the user had said no |
| `reset` | asks again when it next needs the service |

The simulator must be booted. A change that fails says why and exits 1.

## Workflows

### Test the denied state

```bash
baguette privacy revoke --udid <UDID> --bundle-id com.example.app --service camera
baguette launch         --udid <UDID> --bundle-id com.example.app --then-describe-ui
```

### Start every run without the prompts for these services

```bash
baguette privacy grant --udid <UDID> --bundle-id com.example.app --service all
```

An app that asks to send notifications still prompts ([gotchas](#gotchas)).

## Services

`calendar`, `camera`, `contacts`, `contacts-limited`, `location`,
`location-always`, `media-library`, `microphone`, `motion`, `photos`,
`photos-add`, `reminders`, `siri`, and `all`.

`all` takes the fuller of two levels: `contacts` and `location-always`.
`baguette privacy services --udid <UDID> --json` lists them with the actions and
what can't be set. The list is baguette's own, the same for every simulator.

## Gotchas

- **Set it, then launch.** A change to photos or the camera quits the app if it
  is running; a change to location doesn't.
- **Nothing reads access back.** `ok` means the simulator took the change, not
  what the app's status is now. A bundle id no app has is taken too, so check
  the spelling. A grant made before the app is installed holds once it is.
- **Notifications can't be set.** `simctl` has no service for them, so
  answer the app's own prompt.
- **Simulators only.** A real iPhone and an Android emulator answer
  `can't do privacy`.
- **It isn't `simctl privacy` word for word.** On iOS 27.2 `simctl`'s own
  `grant all` and `revoke all` exit 0 and change only location, so baguette
  changes each service in turn. Its `reset` without an app exits 0 and changes
  nothing, so baguette always asks for one. `camera` works, though `simctl`'s
  help leaves it out.

## See also

- [interface](../interface/README.md) and [location](../location/README.md) — other conditions the app runs under
