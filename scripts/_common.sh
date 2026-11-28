#!/usr/bin/env bash
# Sourced by the scripts that run xcodebuild.
#   acquire_build_lock          # one build at a time on this Mac; call once, from the repo root
#   "${XCODE_OVERRIDES[@]}"     # extra build settings for every xcodebuild call (BUNDLE_SUFFIX)
#
# BUNDLE_SUFFIX: give a parallel copy of this folder its own app on the shared simulator, so copies don't
# reinstall over each other. Export it (BUNDLE_SUFFIX=.rehearsal ./scripts/check.sh home) or set it in
# Config/Secrets.xcconfig. The bundle id becomes dev.magictrickcam.app$(BUNDLE_SUFFIX).
XCODE_OVERRIDES=()
if [[ -n "${BUNDLE_SUFFIX:-}" ]]; then XCODE_OVERRIDES+=("BUNDLE_SUFFIX=$BUNDLE_SUFFIX"); fi
#
# 1. Takes ./.build/lock (a directory holding the owner's pid), waiting while another build in this
#    folder holds it. A lock whose process has died is cleared. Released automatically on exit.
# 2. Then waits while an xcodebuild build or test from another folder (for example a rehearsal copy) runs.
# Both waits give up after BUILD_LOCK_TIMEOUT seconds (default 600): the first fails, the second goes ahead.

# True while a real xcodebuild process is building or testing (not downloading platforms or listing).
is_build_command() {
  grep -v -E -- '-downloadPlatform|-runFirstLaunch|-checkFirstLaunchStatus|-showBuildSettings|-list|-version' \
    | grep -q -E ' (build|test|build-for-testing|test-without-building|archive|clean)( |$)'
}

other_xcodebuild_running() {
  local pid
  for pid in $(pgrep -x xcodebuild 2>/dev/null); do
    ps -o args= -p "$pid" 2>/dev/null
  done | is_build_command
}

acquire_build_lock() {
  local lock="$PWD/.build/lock" limit="${BUILD_LOCK_TIMEOUT:-600}" waited=0 holder
  mkdir -p "$PWD/.build"

  until mkdir "$lock" 2>/dev/null; do
    holder="$(cat "$lock/pid" 2>/dev/null || true)"
    if [[ -n "$holder" ]] && ! kill -0 "$holder" 2>/dev/null; then
      rm -rf "$lock"
      continue
    fi
    if (( waited == 0 )); then echo "Waiting for another build in this folder (pid ${holder:-?})…" >&2; fi
    if (( waited >= limit )); then
      echo "Gave up after ${limit}s: $lock is still held. Remove it if no build is running." >&2
      exit 1
    fi
    sleep 2
    waited=$((waited + 2))
  done
  echo $$ >"$lock/pid"
  trap 'rm -rf "'"$lock"'"' EXIT

  waited=0
  while other_xcodebuild_running; do
    if (( waited == 0 )); then echo "Waiting for an xcodebuild in another folder to finish…" >&2; fi
    if (( waited >= limit )); then
      echo "Still running after ${limit}s; building anyway." >&2
      break
    fi
    sleep 3
    waited=$((waited + 3))
  done
}
