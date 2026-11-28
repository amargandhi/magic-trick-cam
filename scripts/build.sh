#!/usr/bin/env bash
# Build the app for the iOS Simulator into ./.build/DerivedData.
# Quiet: prints errors (and warnings from App/ or Tests/) only. Exits non-zero on failure.
#
#   ./scripts/build.sh                 # generic simulator, arm64 only (fast on Apple silicon)
#   DESTINATION="id=<udid>" ./scripts/build.sh
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/_common.sh
acquire_build_lock

DERIVED="./.build/DerivedData"
LOG="./.build/build.log"
DESTINATION="${DESTINATION:-generic/platform=iOS Simulator}"
mkdir -p .build

# Use the versions in Package.resolved and, once packages are checked out, don't ask GitHub again:
# faster, and builds keep working on bad wifi.
PACKAGE_FLAGS=(-onlyUsePackageVersionsFromResolvedFile)
if [[ -d "$DERIVED/SourcePackages/checkouts" ]]; then PACKAGE_FLAGS+=(-skipPackageUpdates); fi

if xcodebuild \
    -project MagicTrickCam.xcodeproj \
    -scheme MagicTrickCam \
    -configuration Debug \
    -destination "$DESTINATION" \
    -derivedDataPath "$DERIVED" \
    -skipPackagePluginValidation \
    "${PACKAGE_FLAGS[@]}" \
    -quiet \
    ARCHS="${ARCHS:-arm64}" \
    COMPILER_INDEX_STORE_ENABLE=NO \
    ${XCODE_OVERRIDES[@]+"${XCODE_OVERRIDES[@]}"} \
    build >"$LOG" 2>&1; then
  # Our own warnings only; third-party package noise stays in the log.
  grep -E "^/.*/(App|Tests)/.*: warning:" "$LOG" | sort -u || true
  echo "Build succeeded: $DERIVED/Build/Products/Debug-iphonesimulator/MagicTrickCam.app"
else
  grep -E "error:|\*\* BUILD FAILED \*\*" "$LOG" | sort -u || tail -n 30 "$LOG"
  echo "Build failed. Full log: $LOG" >&2
  exit 1
fi
