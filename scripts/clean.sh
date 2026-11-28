#!/usr/bin/env bash
# Remove build output (./.build). With --all, also screenshots (./.shots).
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -d ./.build/lock ]] && kill -0 "$(cat ./.build/lock/pid 2>/dev/null || echo 0)" 2>/dev/null; then
  echo "A build is running in this folder; not cleaning." >&2
  exit 1
fi
rm -rf ./.build
if [[ "${1:-}" == "--all" ]]; then
  rm -rf ./.shots
fi
echo "Cleaned."
