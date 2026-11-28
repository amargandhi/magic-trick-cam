#!/usr/bin/env bash
# Run the unit tests (including a StoreKit test purchase) on the preferred simulator.
# Afterwards the app is removed from the simulator, so no test purchase is left behind.
set -euo pipefail
cd "$(dirname "$0")/.."

source scripts/_common.sh
acquire_build_lock

UDID="$(./scripts/simulator.sh)"
LOG="./.build/test.log"
mkdir -p .build

# The first test process after an install gets no StoreKit test products; a throwaway run fixes that.
xcodebuild -project MagicTrickCam.xcodeproj -scheme MagicTrickCam -destination "id=$UDID" \
  -derivedDataPath ./.build/DerivedData -skipPackagePluginValidation -quiet \
  ${XCODE_OVERRIDES[@]+"${XCODE_OVERRIDES[@]}"} \
  test -only-testing:MagicTrickCamTests/StoreKitWarmUp >"./.build/test-warmup.log" 2>&1 || true

if xcodebuild \
    -project MagicTrickCam.xcodeproj \
    -scheme MagicTrickCam \
    -destination "id=$UDID" \
    -derivedDataPath ./.build/DerivedData \
    -skipPackagePluginValidation \
    -quiet \
    ${XCODE_OVERRIDES[@]+"${XCODE_OVERRIDES[@]}"} \
    test -skip-testing:MagicTrickCamTests/StoreKitWarmUp >"$LOG" 2>&1; then
  # The purchase test leaves a StoreKit test purchase in the installed app; remove the app so later
  # runs and screenshots don't start as Pro.
  ./scripts/reset-purchases.sh >/dev/null
  echo "Tests passed."
else
  # Print each failing test and its message from the result bundle; fall back to compiler errors.
  RESULT="$(ls -td ./.build/DerivedData/Logs/Test/*.xcresult 2>/dev/null | head -n 1)"
  if [[ -n "$RESULT" ]]; then
    xcrun xcresulttool get test-results tests --path "$RESULT" 2>/dev/null | python3 -c '
import json, sys
def walk(node, test=None):
    kind = node.get("nodeType")
    if kind == "Test Case":
        test = node.get("name")
    if kind == "Failure Message":
        message = node.get("name")
        print(f"FAIL {test}: {message}")
    for child in node.get("children") or []:
        walk(child, test)
for node in json.load(sys.stdin).get("testNodes", []):
    walk(node)
' || true
  fi
  grep -E "^/.*error:" "$LOG" | sort -u || true
  echo "Tests failed. Full log: $LOG" >&2
  exit 1
fi
