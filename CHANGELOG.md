# Changelog

All notable changes to baguette will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

For releases prior to this changelog, see the
[GitHub Releases](https://github.com/tddworks/baguette/releases) page.

## [Unreleased]

### Added

- **`baguette privacy grant | revoke | reset`** sets what an app on a simulator may reach (photos, camera, microphone, contacts, location and more) without tapping through its prompts; `--service all` covers every one. → [docs](docs/features/privacy/README.md) ([#226](https://github.com/tddworks/baguette/pull/226))

### Fixed

- **Breaking: `scroll` is refused on an iOS 27 or later simulator** (`can't do scroll`); it used to answer `ok` and crash `backboardd` (27.0) or move nothing (27.2). Swipe instead; the browser page's wheel still scrolls. → [docs](docs/wire.md#scroll) ([#138](https://github.com/tddworks/baguette/issues/138), [#224](https://github.com/tddworks/baguette/pull/224))

---

## [0.6.2] - 2026-12-25

### Fixed

- `baguette list` shows a paired iPhone even when Xcode's `devicectl` doesn't say it is a physical device. → [docs](docs/features/real-devices/README.md) ([#219](https://github.com/tddworks/baguette/issues/219))

---

## [0.6.1] - 2026-12-22

### Added

- **`baguette key` takes a modifier alone** (`ShiftLeft`, `ControlLeft`, `AltLeft`, `MetaLeft` and their right-hand keys): it sends the key without typing text. Whether a phone counts it as activity for Auto-Lock is unverified. → [docs](docs/features/keyboard/README.md)
- **`baguette type` and `baguette key` work on a real iPhone**, typing as a hardware keyboard does. A phone reads keys with its keyboard layout: `BAGUETTE_PHONE_KEYBOARD=azerty` types on a French one. → [docs](docs/features/real-devices/README.md) ([#217](https://github.com/tddworks/baguette/pull/217))

### Fixed

- **A real iPhone's live stream and screenshot are tried on Xcode 27.3's CoreDevice (699)**, which renamed what the stream request and `MediaStreamFunctions` ask for. Not yet confirmed on a 699 Mac. → [#220](https://github.com/tddworks/baguette/issues/220)
- A real iPhone whose Mac has a CoreDevice that lacks what the live stream or the touch binds now says which symbols are missing and the CoreDevice version, instead of "CoreDevice is not available on this Mac" for every cause. → [#220](https://github.com/tddworks/baguette/issues/220)

---

## [0.6.0] - 2026-12-14

### Fixed

- After **Start** on the camera card, taking a photo in an app that reads its `resolvedSettings` (react-native-vision-camera's `capturePhoto` does) returns the photo instead of crashing the app. → [docs](docs/features/camera/README.md) ([#212](https://github.com/tddworks/baguette/pull/212))
- The camera card's **Start** with a portrait source gives apps that crop the photo themselves (expo-camera's `takePictureAsync` does) a portrait photo, instead of a landscape strip from its middle. → [docs](docs/features/camera/README.md#gotchas) ([#213](https://github.com/tddworks/baguette/pull/213))
- After **Start** on the camera card, an app built on react-native-vision-camera 5 shows the source, reads its frames and takes photos, instead of crashing as its camera opens. → [docs](docs/features/camera/README.md#gotchas) ([#215](https://github.com/tddworks/baguette/pull/215))

## Older releases

[0.5](docs/changelog/0.5.md) · [0.4](docs/changelog/0.4.md) · [0.3](docs/changelog/0.3.md) · [0.2](docs/changelog/0.2.md) · [0.1](docs/changelog/0.1.md)

[Unreleased]: https://github.com/tddworks/baguette/compare/v0.6.2...HEAD
[0.6.2]: https://github.com/tddworks/baguette/compare/v0.6.1...v0.6.2
[0.6.1]: https://github.com/tddworks/baguette/compare/v0.6.0...v0.6.1
[0.6.0]: https://github.com/tddworks/baguette/compare/v0.5.9...v0.6.0
