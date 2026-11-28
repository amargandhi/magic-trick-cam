#!/usr/bin/env bash
# Independent design critic: sends the newest screenshots to another vendor's model (Codex, profile
# "deep"), read-only, with prompts/p3-critic.md plus SPEC.md if it exists. Writes the critique to
# .shots/critic-<timestamp>.md, prints its path and how long it took.
#
#   ./scripts/critic.sh        # newest 4 screenshots
#   ./scripts/critic.sh 2
#
# Blank screenshots (the iPhone Duo screen that was off) are skipped, so N counts real screens.
# Codex's own log goes to .shots/critic-<timestamp>.log.
set -euo pipefail
cd "$(dirname "$0")/.."

COUNT="${1:-4}"
if [[ ! "$COUNT" =~ ^[1-9][0-9]*$ ]]; then
  echo "Usage: ./scripts/critic.sh [number of screenshots, default 4]" >&2
  exit 2
fi

CODEX="$(command -v codex || true)"
[[ -z "$CODEX" && -x "$HOME/.local/bin/codex" ]] && CODEX="$HOME/.local/bin/codex"
if [[ -z "$CODEX" ]]; then
  echo "codex not found on PATH or in ~/.local/bin." >&2
  exit 1
fi

PROMPT_FILE=prompts/p3-critic.md
[[ -f "$PROMPT_FILE" ]] || { echo "Missing $PROMPT_FILE." >&2; exit 1; }

# Newest first, skipping blank images; then reversed so the critic reads them in the order taken.
SHOTS=()
while IFS= read -r shot; do
  if [[ -n "$shot" ]]; then SHOTS+=("$PWD/$shot"); fi
done < <(
  ls -t .shots/*.png 2>/dev/null | python3 -I -c '
import struct, sys, zlib

def blank(path):
    # A screen that was off is one flat colour: its decoded scanlines hold only a few byte values.
    with open(path, "rb") as f:
        data = f.read()
    pos, idat = 8, b""
    while pos < len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        if kind == b"IDAT":
            idat += data[pos + 8:pos + 8 + length]
        pos += 12 + length
    try:
        return len(set(zlib.decompress(idat))) <= 16
    except zlib.error:
        return False

limit, picked = int(sys.argv[1]), []
for line in sys.stdin:
    path = line.rstrip("\n")
    if path and not blank(path):
        picked.append(path)
        if len(picked) == limit:
            break
print("\n".join(reversed(picked)))
' "$COUNT"
)

if [[ ${#SHOTS[@]} -eq 0 ]]; then
  echo "No screenshots in .shots/. Take some with ./scripts/check.sh <screen> first." >&2
  exit 1
fi

PROMPT="$(cat "$PROMPT_FILE")"
NAMES=""
IMAGE_ARGS=()
for shot in "${SHOTS[@]}"; do
  IMAGE_ARGS+=(-i "$shot")
  NAMES+="${NAMES:+, }$(basename "$shot")"
done
PROMPT+=$'\n\n'"Attached screenshots, in order: $NAMES."
if [[ -f SPEC.md ]]; then
  PROMPT+=$'\n\nSPEC.md:\n\n'"$(cat SPEC.md)"
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
OUT="$PWD/.shots/critic-$STAMP.md"
LOG="$PWD/.shots/critic-$STAMP.log"

echo "Critic: ${#SHOTS[@]} screenshot(s), $NAMES" >&2
START=$(date +%s)
# -i takes several values, so the prompt goes on stdin rather than as the last argument.
if ! "$CODEX" exec -p deep -s read-only --skip-git-repo-check -C "$PWD" \
    -c approval_policy='"never"' "${IMAGE_ARGS[@]}" -o "$OUT" \
    <<<"$PROMPT" >"$LOG" 2>&1; then
  echo "codex failed after $(( $(date +%s) - START )) s. Last lines of $LOG:" >&2
  tail -n 20 "$LOG" >&2
  exit 1
fi
ELAPSED=$(( $(date +%s) - START ))

if [[ ! -s "$OUT" ]]; then
  echo "codex wrote no answer after $ELAPSED s. See $LOG." >&2
  exit 1
fi
echo "$OUT"
echo "Elapsed: $ELAPSED s"
