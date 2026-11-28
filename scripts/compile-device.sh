#!/usr/bin/env bash
# Compile the iPhone and Watch apps for real devices without signing, to catch errors in the code that
# only exists off the Simulator (ARKit, headphone motion). It does not install: use device.sh for that.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/_common.sh
acquire_build_lock

DERIVED="./.build/DerivedData"
LOG="./.build/compile-device.log"
DESTINATION="${DESTINATION:-generic/platform=iOS}"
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
    COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
    ${XCODE_OVERRIDES[@]+"${XCODE_OVERRIDES[@]}"} \
    build >"$LOG" 2>&1; then
  # Our own warnings only; third-party package noise stays in the log.
  grep -E "^/.*/(App|Tests)/.*: warning:" "$LOG" | sort -u || true
  echo "Build succeeded: $DERIVED/Build/Products/Debug-iphoneos/MagicTrickCam.app"
else
  grep -E "error:|\*\* BUILD FAILED \*\*" "$LOG" | sort -u || tail -n 30 "$LOG"
  echo "Build failed. Full log: $LOG" >&2
  exit 1
fi
