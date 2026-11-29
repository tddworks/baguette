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

## How HomePlay handles identities

HomePlay's [NOTICE](https://github.com/surfine/HomePlay/blob/a34e9fedea804b8922cbf9818c203546110ec324/NOTICE)
states that its public source has no identity, while binaries may bundle one.
Its [packaging script](https://github.com/surfine/HomePlay/blob/a34e9fedea804b8922cbf9818c203546110ec324/tooling/make-app.sh)
copies a local `identity/` folder into the app's `Contents/Resources/identity/`.
The [receiver](https://github.com/surfine/HomePlay/blob/a34e9fedea804b8922cbf9818c203546110ec324/Sources/homeplay-receiver/main.swift)
prefers `--identity-dir`, then `HOMEPLAY_IDENTITY_DIR`, then searches build,
app-resource, executable, current-directory and home-directory locations.
Its [identity loader](https://github.com/surfine/HomePlay/blob/a34e9fedea804b8922cbf9818c203546110ec324/Sources/IAP2/Iap2MfiIdentity.swift)
bounds each file to 16 KiB and checks that the key matches the certificate.

The packaging script copies ordinary files. Bundling supplies the identity to
the receiver; it does not conceal it from someone who has the release.
GitHub Secrets keeps build inputs out of source, while a provisioned release
deliberately includes their decoded bytes. Baguette follows this provisioning
pattern with its own receiver and device domain.
