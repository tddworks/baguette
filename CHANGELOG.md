# Changelog

All notable changes to baguette will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

For releases prior to this changelog, see the
[GitHub Releases](https://github.com/tddworks/baguette/releases) page.

## [Unreleased]

### Added

- **`type` and `key` on a real iPhone.** A phone on a cable takes keys through the same CoreDevice Universal HID service as its touches (`0x101`), as a hardware keyboard's reports: `baguette type`, `baguette key` and the `type` / `key` gestures of `baguette input` work on it, with Shift, Option and Command held around the key. A phone reads the keys with its hardware keyboard layout (Settings › General › Keyboard › Hardware Keyboard), so `BAGUETTE_PHONE_KEYBOARD=azerty` types text through the keys of a French AZERTY phone (`us` is the default). → [docs](docs/features/real-devices/design.md#keys) ([#216](https://github.com/tddworks/baguette/issues/216))

---

## [0.6.0] - 2026-12-14

### Fixed

- After **Start** on the camera card, taking a photo in an app that reads its `resolvedSettings` (react-native-vision-camera's `capturePhoto` does) returns the photo instead of crashing the app. → [docs](docs/features/camera/README.md) ([#212](https://github.com/tddworks/baguette/pull/212))
- The camera card's **Start** with a portrait source gives apps that crop the photo themselves (expo-camera's `takePictureAsync` does) a portrait photo, instead of a landscape strip from its middle. → [docs](docs/features/camera/README.md#gotchas) ([#213](https://github.com/tddworks/baguette/pull/213))
- After **Start** on the camera card, an app built on react-native-vision-camera 5 shows the source, reads its frames and takes photos, instead of crashing as its camera opens. → [docs](docs/features/camera/README.md#gotchas) ([#215](https://github.com/tddworks/baguette/pull/215))

## Older releases

[0.5](docs/changelog/0.5.md) · [0.4](docs/changelog/0.4.md) · [0.3](docs/changelog/0.3.md) · [0.2](docs/changelog/0.2.md) · [0.1](docs/changelog/0.1.md)

[Unreleased]: https://github.com/tddworks/baguette/compare/v0.6.0...HEAD
[0.6.0]: https://github.com/tddworks/baguette/compare/v0.5.9...v0.6.0
