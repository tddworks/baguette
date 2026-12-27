# Changelog

All notable changes to baguette will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

For releases prior to this changelog, see the
[GitHub Releases](https://github.com/tddworks/baguette/releases) page.

## [Unreleased]

---

## [0.7.0] - 2026-12-27

### Added

- **`baguette privacy grant | revoke | reset`** sets what an app on a simulator may reach (photos, camera, microphone, contacts, location and more) without tapping through its prompts; `--service all` covers every one. → [docs](docs/features/privacy/README.md) ([#226](https://github.com/tddworks/baguette/pull/226))

### Fixed

- **Breaking: `scroll` is refused on an iOS 27 or later simulator** (`can't do scroll`); it used to answer `ok` and crash `backboardd` (27.0) or move nothing (27.2). Swipe instead; the browser page's wheel still scrolls. → [docs](docs/wire.md#scroll) ([#138](https://github.com/tddworks/baguette/issues/138), [#224](https://github.com/tddworks/baguette/pull/224))

## Older releases

[0.6](docs/changelog/0.6.md) · [0.5](docs/changelog/0.5.md) · [0.4](docs/changelog/0.4.md) · [0.3](docs/changelog/0.3.md) · [0.2](docs/changelog/0.2.md) · [0.1](docs/changelog/0.1.md)

[Unreleased]: https://github.com/tddworks/baguette/compare/v0.7.0...HEAD
[0.7.0]: https://github.com/tddworks/baguette/compare/v0.6.2...v0.7.0
