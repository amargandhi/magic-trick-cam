#!/usr/bin/env bash
# Build, boot the preferred simulator (iPhone Duo if available, else the newest iPhone), install, launch.
# Arguments go to the app:   ./scripts/run.sh -screen paywall
# Pick a device:             SIMULATOR="iPhone 17 Pro" ./scripts/run.sh
# Note: StoreKit test purchases need Xcode (Product > Run). Launched from here, the paywall shows a
# labelled preview of Products.storekit prices and buying is off.
set -euo pipefail
cd "$(dirname "$0")/.."

UDID="$(./scripts/simulator.sh)"
DESTINATION="id=$UDID" ./scripts/build.sh

APP="./.build/DerivedData/Build/Products/Debug-iphonesimulator/MagicTrickCam.app"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"

if [[ -z "${HEADLESS:-}" ]]; then
  open -a Simulator --args -CurrentDeviceUDID "$UDID" >/dev/null 2>&1 || true
fi
xcrun simctl install "$UDID" "$APP"
xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
xcrun simctl launch "$UDID" "$BUNDLE_ID" "$@" >/dev/null
echo "Launched $BUNDLE_ID on $(xcrun simctl list devices | grep "$UDID" | sed -E 's/^ +//; s/ \(.*//')"
