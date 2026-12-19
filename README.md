# CardMuse for iOS

Apply custom Wallet card artwork directly on your iPhone. Works on iOS 27.0 to 27.3.

Based on [Facet](https://github.com/huami1314/Facet) by huamidev (GPL-3.0).

## How it works

1. **Design** your card in the [CardMuse studio](https://cardmuse.app) — free PNG export
2. **Transfer** the PNG to your iPhone (AirDrop, iCloud, Files, or any messenger)
3. **Open CardMuse iOS**, pick your Wallet card, select the PNG
4. **Crop and apply** — done in 2 taps

## Why this exists

Apple patched AirTraffic (the USB sync method all desktop tools use) in iOS 27.2 beta 3.  
The CardMuse app for Mac and Windows covers iOS 18 to 27.0.  
This iPhone app runs on iOS 27.0 to 27.3 and writes on the device using hotd0g (on-device sandbox escape).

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

- **iOS 27.0 to 27.3**: supported, writes on the device via hotd0g.
- **iOS 18 to 27.0**: use the CardMuse app for Mac or Windows instead.
- OS in range but the on-device writer is unreachable (build not signed for it,
  or Wallet access refused): the app says so and asks you to install it again
  with iloader.

See `Sources/Core/PlatformSupport.swift`.

## Install on iPhone

You install the app once from a Mac or Windows PC:

1. Download the CardMuse `.ipa` file from the [releases](https://github.com/yuska077/cardmuse-ios/releases).
2. Open [iloader](https://iloader.app/), sign in with a free Apple ID, connect the iPhone and click Import IPA.
3. On the iPhone, turn on Developer Mode and trust your Apple ID in Settings.

Full guide with pictures: https://cardmuse.app/ios

No jailbreak required.

## License

CardMuse for iOS is based on **Facet** by huamidev (https://github.com/huami1314/Facet),
GPL-3.0. This app is a derivative and is therefore licensed **GPL-3.0** too — the
full text is in [`LICENSE`](LICENSE). Upstream credits carried over from Facet are
listed in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

CardMuse brand and trade dress are proprietary and not covered by the GPL.
