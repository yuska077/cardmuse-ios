#!/bin/zsh
# Build a signed Debug build, install it on the connected iPhone and launch it.
# Usage: scripts/device-run.sh [--console SECONDS]
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate -q
DEVICE=$(xcrun devicectl list devices 2>/dev/null | awk '/physical/ && (/connected/ || /available/) {for(i=1;i<=NF;i++) if($i ~ /^[0-9A-F]{8}-[0-9A-F]{16}$/) print $i}' | head -1)
[[ -n "$DEVICE" ]] || { echo "No connected iPhone"; exit 1; }
xcodebuild -project CardMuse.xcodeproj -scheme CardMuse -configuration Debug \
  -destination "id=$DEVICE" -derivedDataPath build/DerivedData -allowProvisioningUpdates \
  -quiet build
APP=build/DerivedData/Build/Products/Debug-iphoneos/CardMuse.app
xcrun devicectl device install app --device "$DEVICE" "$APP" >/dev/null
echo "Installed on $DEVICE"
if [[ "${1:-}" == "--console" ]]; then
  xcrun devicectl device process launch --console --terminate-existing --device "$DEVICE" app.cardmuse.ios &
  PID=$!
  sleep "${2:-20}"
  kill $PID 2>/dev/null || true
else
  xcrun devicectl device process launch --terminate-existing --device "$DEVICE" app.cardmuse.ios >/dev/null
  echo "Launched"
fi
