#!/usr/bin/env bash
# Build for a real iPhone, install and launch. ARKit, the Watch link and recording only work on a device.
#
#   ./scripts/device.sh                 # the one connected iPhone
#   DEVICE="<udid>" ./scripts/device.sh # pick one when several are connected
#
# This registers the connected iPhone on your developer team if it is not registered yet, and lets
# Xcode create the development profiles for the app. Run it only when you mean to do that.
# Needs: the iPhone plugged in, unlocked, trusted, with Developer Mode on; you signed in to Xcode
# (Settings > Accounts); and your team id in Config/Secrets.xcconfig (DEVELOPMENT_TEAM = XXXXXXXXXX).
# The Watch app is embedded in the iPhone app: after the install it appears on the paired Watch
# (or install it from the Watch app on the iPhone, under Available Apps).
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/_common.sh

TEAM="$(grep -E '^DEVELOPMENT_TEAM *= *[A-Z0-9]{10}' Config/Secrets.xcconfig 2>/dev/null | tail -1 | sed -E 's/.*= *//; s/ .*//' || true)"
if [[ -z "$TEAM" ]]; then
  echo "No team id. Sign in to Xcode (Settings > Accounts), then put this in Config/Secrets.xcconfig:" >&2
  echo "  DEVELOPMENT_TEAM = <your 10-character team id>" >&2
  exit 2
fi

LIST="$(mktemp -t devices).json"
trap 'rm -f "$LIST"' EXIT
xcrun devicectl list devices --json-output "$LIST" >/dev/null 2>&1 || true

# Prints "<udid> <coredevice id> <name>" for each physical iPhone or iPad.
PHONES="$(python3 -I - "$LIST" <<'PY'
import json, sys
try:
    devices = json.load(open(sys.argv[1]))["result"]["devices"]
except Exception:
    devices = []
for d in devices:
    hw = d.get("hardwareProperties", {})
    if hw.get("reality", "physical") != "physical":
        continue
    if hw.get("platform") != "iOS":
        continue
    udid = hw.get("udid") or d.get("identifier")
    name = d.get("deviceProperties", {}).get("name", "iPhone")
    print(udid, d.get("identifier"), name)
PY
)"

if [[ -n "${DEVICE:-}" ]]; then
  PHONES="$(grep -F "$DEVICE" <<<"$PHONES" || true)"
fi
COUNT="$(grep -c . <<<"$PHONES" || true)"
if [[ "$COUNT" -eq 0 ]]; then
  echo "No iPhone found. Plug it in, unlock it, tap Trust, and turn on Developer Mode" >&2
  echo "(Settings > Privacy & Security > Developer Mode)." >&2
  exit 2
elif [[ "$COUNT" -gt 1 ]]; then
  echo "More than one device. Choose one with DEVICE=<udid>:" >&2
  echo "$PHONES" >&2
  exit 2
fi
read -r UDID CORE_ID NAME <<<"$PHONES"

acquire_build_lock
DERIVED="./.build/DerivedData"
LOG="./.build/device.log"
mkdir -p .build
echo "Building for $NAME…"
if ! xcodebuild \
    -project MagicTrickCam.xcodeproj \
    -scheme MagicTrickCam \
    -configuration Debug \
    -destination "id=$UDID" \
    -derivedDataPath "$DERIVED" \
    -skipPackagePluginValidation \
    -onlyUsePackageVersionsFromResolvedFile \
    -allowProvisioningUpdates \
    -allowProvisioningDeviceRegistration \
    -quiet \
    DEVELOPMENT_TEAM="$TEAM" \
    COMPILER_INDEX_STORE_ENABLE=NO \
    ${XCODE_OVERRIDES[@]+"${XCODE_OVERRIDES[@]}"} \
    build >"$LOG" 2>&1; then
  grep -E "error:|\*\* BUILD FAILED \*\*" "$LOG" | sort -u || tail -n 30 "$LOG"
  echo "Device build failed. Full log: $LOG" >&2
  exit 1
fi

APP="$DERIVED/Build/Products/Debug-iphoneos/MagicTrickCam.app"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"
xcrun devicectl device install app --device "$CORE_ID" "$APP" >/dev/null
xcrun devicectl device process launch --device "$CORE_ID" --terminate-existing "$BUNDLE_ID" "$@" >/dev/null
echo "Launched $BUNDLE_ID on $NAME"
