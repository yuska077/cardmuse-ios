#!/bin/zsh
# Build for the simulator and capture each main screen into build/screens.
set -euo pipefail
cd "$(dirname "$0")/.."
SIM=${SIM:-$(xcrun simctl list devices booted | grep -oE "[0-9A-F-]{36}" | head -1)}
xcodegen generate -q
xcodebuild -project CardMuse.xcodeproj -scheme CardMuse -configuration Debug -sdk iphonesimulator \
  -derivedDataPath build/DerivedDataSim -quiet build
xcrun simctl install "$SIM" build/DerivedDataSim/Build/Products/Debug-iphonesimulator/CardMuse.app
mkdir -p build/screens
splash() {
  xcrun simctl terminate "$SIM" app.cardmuse.ios 2>/dev/null || true
  xcrun simctl launch "$SIM" app.cardmuse.ios -onboarding.done.v1 YES >/dev/null
  sleep 0.7; xcrun simctl io "$SIM" screenshot build/screens/splash.png >/dev/null 2>&1; echo build/screens/splash.png
}
shot() { # name, args...
  local name=$1; shift
  xcrun simctl terminate "$SIM" app.cardmuse.ios 2>/dev/null || true
  xcrun simctl launch "$SIM" app.cardmuse.ios -cm.nosplash YES "$@" >/dev/null
  sleep ${WAIT:-14}
  xcrun simctl io "$SIM" screenshot "build/screens/$name.png" >/dev/null 2>&1
  echo "build/screens/$name.png"
}
shot onboarding1 -onboarding.done.v1 NO -cm.page 0
shot onboarding2 -onboarding.done.v1 NO -cm.page 1
shot onboarding3 -onboarding.done.v1 NO -cm.page 2
shot cards -onboarding.done.v1 YES -cm.tab 0
shot studio -onboarding.done.v1 YES -cm.tab 1
shot access -onboarding.done.v1 YES -cm.tab 2
shot preview -onboarding.done.v1 YES -cm.tab 1 -cm.preview YES
splash
