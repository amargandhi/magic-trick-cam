#!/usr/bin/env bash
# Print the UDID of the preferred simulator, creating and booting it if needed.
# Preference: $SIMULATOR (name or UDID) > an iPhone 17 Pro Max (the phone this app is designed for) >
# the newest iPhone, on the newest iOS runtime.
set -euo pipefail

python3 - "${SIMULATOR:-}" <<'PY'
import json, subprocess, sys

def simctl(*args):
    return subprocess.check_output(["xcrun", "simctl", *args], text=True)

def listing(*args):
    return json.loads(simctl("list", *args, "-j"))

def fail(message):
    print(message, file=sys.stderr)
    sys.exit(1)

def version(text):
    return [int(part) for part in text.split(".") if part.isdigit()]

wanted = sys.argv[1]
runtimes = [r for r in listing("runtimes")["runtimes"]
            if r.get("isAvailable") and r.get("platform", "iOS") == "iOS"
            and ".iOS-" in r["identifier"]]
if not runtimes:
    fail("No iOS simulator runtime installed. Run: xcodebuild -downloadPlatform iOS")
runtimes.sort(key=lambda r: version(r["version"]), reverse=True)
devices = listing("devices", "available")["devices"]
all_types = listing("devicetypes")["devicetypes"]

def iphones(runtime):
    # A device type can exist without the runtime supporting it.
    types = runtime.get("supportedDeviceTypes") or all_types
    return [t for t in types if t.get("productFamily") == "iPhone" or t["name"].startswith("iPhone")]

udid = None
if wanted:
    for group in devices.values():
        for device in group:
            if wanted in (device["udid"], device["name"]):
                udid = device["udid"]
    if not udid:
        fail(f"No available simulator named {wanted!r}. See: xcrun simctl list devices available")
else:
    # Prefer the target phone on the newest runtime that supports it; else the newest iPhone on the newest runtime.
    target = "iPhone 17 Pro Max"
    choice = None
    for runtime in runtimes:
        matches = [t for t in iphones(runtime) if t["name"] == target]
        if matches:
            choice = (runtime, matches[0])
            break
    if choice is None:
        runtime = runtimes[0]
        phones = iphones(runtime)
        if not phones:
            fail(f"No iPhone device types for {runtime['name']}.")
        newest = max(t.get("minRuntimeVersion", 0) for t in phones)
        latest = [t for t in phones if t.get("minRuntimeVersion", 0) == newest]
        pros = [t for t in latest if t["name"].endswith(" Pro")]
        choice = (runtime, (pros or latest)[0])
    runtime, chosen = choice
    candidates = [d for d in devices.get(runtime["identifier"], [])
                  if d.get("deviceTypeIdentifier") == chosen["identifier"]]
    candidates.sort(key=lambda d: d["state"] != "Booted")
    if candidates:
        udid = candidates[0]["udid"]
    else:
        udid = simctl("create", chosen["name"], chosen["identifier"], runtime["identifier"]).strip()
        print(f"Created simulator {chosen['name']} ({runtime['name']})", file=sys.stderr)

subprocess.run(["xcrun", "simctl", "boot", udid], capture_output=True)
subprocess.run(["xcrun", "simctl", "bootstatus", udid, "-b"], check=True, capture_output=True)
print(udid)
PY
