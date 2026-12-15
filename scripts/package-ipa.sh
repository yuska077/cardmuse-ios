#!/bin/zsh
# Build an unsigned Release .ipa for SideStore/AltStore (they re-sign it with
# the user's Apple ID) plus a source zip for the GPL-3.0 offer.
# Output: build/release/CardMuse-<version>.ipa, CardMuse-<version>-source.zip, apps.json
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" Info.plist)
OUT=build/release
rm -rf "$OUT" && mkdir -p "$OUT/Payload"
xcodegen generate -q
xcodebuild -project CardMuse.xcodeproj -scheme CardMuse -configuration Release -sdk iphoneos \
  -derivedDataPath build/DerivedDataRelease CODE_SIGNING_ALLOWED=NO -quiet build
cp -R build/DerivedDataRelease/Build/Products/Release-iphoneos/CardMuse.app "$OUT/Payload/"
(cd "$OUT" && zip -qry "CardMuse-$VERSION.ipa" Payload && rm -rf Payload)
git archive --format=zip --prefix="cardmuse-ios-$VERSION/" -o "$OUT/CardMuse-$VERSION-source.zip" HEAD .
IPA="$OUT/CardMuse-$VERSION.ipa"
SIZE=$(stat -f %z "$IPA")
SHA=$(shasum -a 256 "$IPA" | cut -d' ' -f1)
echo "version=$VERSION build=$BUILD size=$SIZE sha256=$SHA"
echo "$IPA"
