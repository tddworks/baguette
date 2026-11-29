---
description: Provision a CarPlay accessory identity into a Baguette build, or override the bundled identity with a custom folder.
---

# CarPlay identity and packaging

A provisioned Baguette build can receive native USB CarPlay immediately:
plug in the iPhone, unlock it, choose **Baguette · USB**, and **Connect**.
Allow the iPhone’s CarPlay prompt. No identity folder entry is needed.

The receiver uses `identity.pk8` (P-256 private key) and `certificate.p7b`
(accessory certificate). Bundling these files supplies the car’s identity;
it does not make Baguette an Apple-certified accessory. Experimental identities
may stop authenticating after an iOS update.

## Override the identity

In the car popover, enter a **Custom identity folder** containing both files.
Clear the field to use the bundled identity again. Baguette remembers this
choice per iPhone. A missing or invalid custom identity fails visibly; it
does not fall back to a bundled identity or to CarPlay Simulator.

For CLI use, `BAGUETTE_CARPLAY_IDENTITY_DIR` supplies the custom directory.
The source snapshot contains no identity. A build without bundled files asks
for a custom folder when connecting native CarPlay. Apple CarPlay Simulator
uses its own authentication and needs neither file.

## Provision a local build

Use an identity you have chosen to include in the build:

```sh
export BAGUETTE_CARPLAY_BUNDLE_IDENTITY_DIR=/absolute/path/to/offline-mfi
./build.sh
./Baguette serve
```

For a direct SwiftPM build, stage the identity first:

```sh
BAGUETTE_CARPLAY_BUNDLE_IDENTITY_DIR=/absolute/path/to/offline-mfi \
  python3 scripts/stage-carplay-identity.py
swift build -c release
```

The staging step reads both files before writing either, bounds their sizes,
and never prints their contents. The provisioned files are ignored by Git.
They are deliberately included in the built resource bundle: distribute the
executable together with `Baguette_Baguette.bundle`. A USB receiver also needs
`libimobiledevice`; the Homebrew formula installs it, while manual installs use
`brew install libimobiledevice`.

## Provision a release

The release workflow accepts two repository secrets, each containing base64
for the corresponding file:

- `BAGUETTE_CARPLAY_IDENTITY_PK8_BASE64`
- `BAGUETTE_CARPLAY_CERTIFICATE_P7B_BASE64`

Both must be present to provision an identity. If neither is set, the release
build contains no identity and users must supply a custom folder. Configure the
secrets before publishing a provisioned build. The release archive and Homebrew
install already keep the resource bundle beside the executable.

## Bundled credentials

A provisioned release includes both identity files in its resource bundle.
GitHub Secrets keeps the build inputs out of source; the distributed bundle
contains the decoded files so the receiver can authenticate without setup.
