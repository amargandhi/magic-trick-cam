#!/usr/bin/env bash
# Delete the app from the preferred simulator, which also deletes its StoreKit test purchases,
# so the next ./scripts/run.sh or ./scripts/check.sh starts not Pro and with fresh onboarding.
# Verified for purchases made in the simulator by ./scripts/test.sh. For purchases made while running
# from Xcode, use Xcode: Debug > StoreKit > Manage Transactions.
set -euo pipefail
cd "$(dirname "$0")/.."

UDID="$(./scripts/simulator.sh)"
APP="./.build/DerivedData/Build/Products/Debug-iphonesimulator/MagicTrickCam.app"
if [[ -f "$APP/Info.plist" ]]; then
  BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"
else
  BUNDLE_ID="dev.magictrickcam.app${BUNDLE_SUFFIX:-}"
fi
xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
xcrun simctl uninstall "$UDID" "$BUNDLE_ID"
echo "Removed $BUNDLE_ID and its test purchases from the simulator."
