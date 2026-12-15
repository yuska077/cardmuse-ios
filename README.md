# CardMuse for iOS

Apply custom Wallet card artwork directly on your iPhone. Works on iOS 16.0–27.3+.

Based on [Facet](https://github.com/huami1314/Facet) by huamidev (GPL-3.0).

## How it works

1. **Design** your card in the [CardMuse studio](https://cardmuse.app) — free PNG export
2. **Transfer** the PNG to your iPhone (AirDrop, iCloud, Files, or any messenger)
3. **Open CardMuse iOS**, pick your Wallet card, select the PNG
4. **Crop and apply** — done in 2 taps

## Why this exists

Apple patched AirTraffic (the USB sync method all desktop tools use) in iOS 27.2 beta 3.  
The CardMuse desktop app (Mac/Windows) works for iOS 18.0–27.1.  
This iOS companion app fills the gap for iOS 27.2+ using hotd0g (on-device sandbox escape).

## Build

Requires Xcode 16+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
# Install XcodeGen
brew install xcodegen

# Generate Xcode project
cd apps/cardmuse-ios
xcodegen generate

# Open and build
open CardMuse.xcodeproj
```

## Supported versions

The app checks the running iOS version on launch and before every apply:

- **iOS 16.0 – 27.3 RC** — supported, writes on-device via hotd0g.
- **Older than 16.0** — blocked with a clear message; the write path is not available.
- OS in range but the on-device writer is unreachable (build not signed for it,
  or Wallet access refused) — the app says so and asks you to reinstall from
  AltStore / SideStore / LiveContainer.

See `Sources/Core/PlatformSupport.swift`.

## Install on iPhone

Sideload via:
- [AltStore](https://altstore.io)
- [SideStore](https://sidestore.io)
- [LiveContainer](https://github.com/khanhduytran0/LiveContainer)

No jailbreak required.

## License

CardMuse for iOS is based on **Facet** by huamidev (https://github.com/huami1314/Facet),
GPL-3.0. This app is a derivative and is therefore licensed **GPL-3.0** too — the
full text is in [`LICENSE`](LICENSE). Upstream credits carried over from Facet are
listed in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

CardMuse brand and trade dress are proprietary and not covered by the GPL.
