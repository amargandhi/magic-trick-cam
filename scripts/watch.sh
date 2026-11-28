#!/usr/bin/env bash
# Build the Watch app for the paired Apple Watch and install it straight onto the Watch.
#
#   ./scripts/watch.sh                  # the one paired Apple Watch
#   WATCH="<udid>" ./scripts/watch.sh   # pick one when several are paired
#   ./scripts/watch.sh --no-install     # build only
#
# This registers the Watch on your developer team if it is not registered yet, and lets Xcode create
# the development profiles for the Watch app. Run it only when you mean to do that.
# Needs: the iPhone paired with the Watch and plugged in or on the same network; the Watch unlocked,
# on its charger or awake, with Developer Mode on (Settings > Privacy & Security > Developer Mode);
# you signed in to Xcode; your team id in Config/Secrets.xcconfig (DEVELOPMENT_TEAM = XXXXXXXXXX).
# If installing to the Watch fails, reinstall the iPhone app (./scripts/device.sh), which embeds the
# Watch app, and install it from the Watch app on the iPhone under Available Apps.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/_common.sh

INSTALL=1
if [[ "${1:-}" == "--no-install" ]]; then INSTALL=0; fi

TEAM="$(grep -E '^DEVELOPMENT_TEAM *= *[A-Z0-9]{10}' Config/Secrets.xcconfig 2>/dev/null | tail -1 | sed -E 's/.*= *//; s/ .*//' || true)"
if [[ -z "$TEAM" ]]; then
  echo "No team id. Sign in to Xcode (Settings > Accounts), then put this in Config/Secrets.xcconfig:" >&2
  echo "  DEVELOPMENT_TEAM = <your 10-character team id>" >&2
  exit 2
fi

LIST="$(mktemp -t devices).json"
trap 'rm -f "$LIST"' EXIT
xcrun devicectl list devices --json-output "$LIST" >/dev/null 2>&1 || true

# Prints "<udid> <coredevice id> <name>" for each physical Apple Watch.
WATCHES="$(python3 -I - "$LIST" <<'PY'
import json, sys
try:
    devices = json.load(open(sys.argv[1]))["result"]["devices"]
except Exception:
    devices = []
for d in devices:
    hw = d.get("hardwareProperties", {})
    if hw.get("reality", "physical") != "physical":
        continue
    if hw.get("platform") != "watchOS":
        continue
    udid = hw.get("udid") or d.get("identifier")
    name = d.get("deviceProperties", {}).get("name", "Apple Watch").replace(" ", "_")
    print(udid, d.get("identifier"), name)
PY
)"

if [[ -n "${WATCH:-}" ]]; then
  WATCHES="$(grep -F "$WATCH" <<<"$WATCHES" || true)"
fi
COUNT="$(grep -c . <<<"$WATCHES" || true)"
if [[ "$COUNT" -eq 0 ]]; then
  echo "No Apple Watch found. Keep the paired iPhone plugged in and unlocked, wake the Watch, and" >&2
  echo "turn on Developer Mode on the Watch (Settings > Privacy & Security > Developer Mode)." >&2
  exit 2
elif [[ "$COUNT" -gt 1 ]]; then
  echo "More than one Apple Watch. Choose one with WATCH=<udid>:" >&2
  echo "$WATCHES" >&2
  exit 2
fi
read -r UDID CORE_ID NAME <<<"$WATCHES"

acquire_build_lock
DERIVED="./.build/DerivedData"
LOG="./.build/watch.log"
mkdir -p .build
echo "Building the Watch app for $NAME…"
if ! xcodebuild \
    -project MagicTrickCam.xcodeproj \
    -scheme MagicTrickCamWatch \
    -configuration Debug \
    -destination "id=$UDID" \
    -destination-timeout "${DESTINATION_TIMEOUT:-600}" \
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
  echo "Watch build failed. Full log: $LOG" >&2
  exit 1
fi

APP="$(find "$DERIVED/Build/Products/Debug-watchos" -maxdepth 1 -name '*.app' -print -quit 2>/dev/null || true)"
if [[ -z "$APP" ]]; then
  echo "Built, but no .app found in $DERIVED/Build/Products/Debug-watchos" >&2
  exit 1
fi
echo "Built $APP"
if (( INSTALL == 0 )); then exit 0; fi

BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"
echo "Installing $BUNDLE_ID on $NAME (a first install can take a few minutes)…"
xcrun devicectl device install app --device "$CORE_ID" "$APP"
echo "Installed $BUNDLE_ID on $NAME. Open it from the Watch's app list."
