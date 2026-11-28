#!/usr/bin/env bash
# Fresh screenshot of one screen from the current code: build, reinstall, launch with -screen <name>,
# wait until the app reports that screen has drawn, then screenshot. Prints the PNG path.
#
#   ./scripts/check.sh paywall
#   ./scripts/check.sh home --dark
#   ./scripts/check.sh paywall --large-text
#   ./scripts/check.sh onboarding -demo        # anything after the flags goes to the app
#   SETTLE=5 ./scripts/check.sh paywall       # wait longer for chained presentations (default 1 s)
#
# Screens: onboarding, home, detail, locked, paywall, success, or any name a view reports with
# .renderSignal(...) (see App/Support/LaunchScreen.swift). Debug builds only (the app writes a marker).
# Each run passes a token that the app writes back, so a marker from another copy's build never counts.
set -euo pipefail
cd "$(dirname "$0")/.."

SCREEN="${1:-}"
if [[ ! "$SCREEN" =~ ^[a-z][a-z-]*$ ]]; then
  echo "Usage: [SETTLE=seconds] ./scripts/check.sh <screen> [--dark] [--large-text] [app args]" >&2
  echo "  screen: onboarding, home, detail, locked, paywall, success, or a name from .renderSignal(...)" >&2
  exit 2
fi
shift

APPEARANCE=light
CONTENT_SIZE=large
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dark) APPEARANCE=dark; shift ;;
    --large-text) CONTENT_SIZE=accessibility-extra-extra-extra-large; shift ;;
    *) break ;;
  esac
done

UDID="$(./scripts/simulator.sh)"
DESTINATION="id=$UDID" ./scripts/build.sh >&2

APP="./.build/DerivedData/Build/Products/Debug-iphonesimulator/MagicTrickCam.app"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"

xcrun simctl ui "$UDID" appearance "$APPEARANCE"
xcrun simctl ui "$UDID" content_size "$CONTENT_SIZE"
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 >/dev/null 2>&1 || true
xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
xcrun simctl install "$UDID" "$APP"

MARKER="$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data)/Library/Caches/rendered-screen"
TOKEN="$(printf '%s' "$PWD" | shasum | cut -c1-8)-$$"
EXPECTED="$SCREEN $TOKEN"
rm -f "$MARKER"
xcrun simctl launch "$UDID" "$BUNDLE_ID" -screen "$SCREEN" -renderToken "$TOKEN" "$@" >/dev/null

# Wait up to 30 seconds for this launch to say the screen has drawn.
for _ in $(seq 1 150); do
  [[ "$(cat "$MARKER" 2>/dev/null || true)" == "$EXPECTED" ]] && break
  sleep 0.2
done
if [[ "$(cat "$MARKER" 2>/dev/null || true)" != "$EXPECTED" ]]; then
  echo "Timed out: the app never reported that '$SCREEN' drew. Is the name right, is the screen reachable" >&2
  echo "(for example 'locked' while Pro is active), or did the app crash? See ~/Library/Logs/DiagnosticReports." >&2
  exit 1
fi

# Let presentation animations (sheet slide, push, fades) finish before capturing.
sleep "${SETTLE:-1}"
./scripts/shot.sh "$UDID"

# If another copy relaunched the same app meanwhile, the picture may not be ours.
RUNNING="$(xcrun simctl spawn "$UDID" launchctl list 2>/dev/null || true)"
if [[ "$(cat "$MARKER" 2>/dev/null || true)" != "$EXPECTED" ]] || [[ "$RUNNING" != *"UIKitApplication:$BUNDLE_ID["* ]]; then
  echo "Warning: the app was replaced or quit while capturing; the screenshot may show another build. Use BUNDLE_SUFFIX for parallel copies." >&2
fi
