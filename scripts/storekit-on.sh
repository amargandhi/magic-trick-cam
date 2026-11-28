#!/usr/bin/env bash
# Switch on StoreKit testing for the app in the preferred simulator, so apps launched by
# ./scripts/run.sh or ./scripts/check.sh load the Products.storekit plans and show the real,
# enabled purchase button instead of the "Debug · Preview" fallback.
# It runs a StoreKitTest warm-up (two short test runs: the first after an install never gets products).
# Undo with ./scripts/reset-purchases.sh, which removes the app.
set -euo pipefail
cd "$(dirname "$0")/.."

source scripts/_common.sh
acquire_build_lock

UDID="$(./scripts/simulator.sh)"
mkdir -p .build
for _ in 1 2; do
  xcodebuild -project MagicTrickCam.xcodeproj -scheme MagicTrickCam -destination "id=$UDID" \
    -derivedDataPath ./.build/DerivedData -skipPackagePluginValidation -quiet \
    ${XCODE_OVERRIDES[@]+"${XCODE_OVERRIDES[@]}"} \
    test -only-testing:MagicTrickCamTests/StoreKitWarmUp >"./.build/storekit-on.log" 2>&1 || {
      echo "StoreKit warm-up failed. Log: ./.build/storekit-on.log" >&2
      exit 1
    }
done
echo "StoreKit testing is on for the app in this simulator."
