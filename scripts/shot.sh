#!/usr/bin/env bash
# Screenshot the booted simulator to ./.shots/<timestamp>.png and print the path.
# A device with two screens (a foldable simulator) gets one file per screen, <timestamp>-outer.png (closed display)
# and <timestamp>-inner.png (open display); the screen that is off comes out black.
#   ./scripts/shot.sh            # booted simulator
#   ./scripts/shot.sh <udid>
set -euo pipefail
cd "$(dirname "$0")/.."

DEVICE="${1:-booted}"
mkdir -p .shots
BASE="$PWD/.shots/$(date +%Y%m%d-%H%M%S)"

if OUT="$(xcrun simctl io "$DEVICE" screenshot --type=png "$BASE.png" 2>&1)"; then
  echo "$BASE.png"
  exit 0
fi

if grep -q -- "--display=" <<<"$OUT"; then
  # Lines look like: "--display=3  LCD-1 (primary-1) 2007x2853". Smallest area = outer screen.
  grep -oE -- "--display=[0-9]+ .* [0-9]+x[0-9]+" <<<"$OUT" \
    | sed -E 's/--display=([0-9]+) .* ([0-9]+)x([0-9]+)$/\1 \2 \3/' \
    | awk '{ print $2 * $3, $1 }' | sort -n \
    | while read -r _ display; do
        if [[ -z "${seen:-}" ]]; then name=outer; seen=1; else name=inner; fi
        xcrun simctl io "$DEVICE" screenshot --type=png --display="$display" "$BASE-$name.png" >/dev/null 2>&1 \
          && echo "$BASE-$name.png"
      done
  exit 0
fi

echo "No booted simulator. Run ./scripts/run.sh first." >&2
exit 1
