#!/bin/bash
# Runs every check without changing the sleep setting or asking for a password.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

app="$work/Trial.app"
mkdir -p "$app/Contents/MacOS"
bin="$app/Contents/MacOS/Trial"
swiftc -target arm64-apple-macos26.0 Sources/*.swift Tests/*.swift -o "$bin"
/usr/libexec/PlistBuddy -c 'Add :CFBundleIdentifier string local.sleepless.trial' \
  -c 'Add :CFBundleExecutable string Trial' -c 'Add :LSUIElement bool true' "$app/Contents/Info.plist" >/dev/null

"$bin"

"$bin" rule > "$work/rule"
/usr/sbin/visudo -cf "$work/rule" >/dev/null && echo "ok      administrator rule is valid"
"$bin" script | /bin/sh -n && echo "ok      install script is valid"

"$bin" disarm "$work/disarmed"; sleep 0.5
[[ ! -e "$work/disarmed" ]] && echo "ok      normal stop: the watchdog stays quiet"

# Launched like a real app, then killed without warning.
open -n "$app" --args watchdog "$work/restored"
for _ in {1..50}; do pid=$(pgrep -f "$bin watchdog" | head -1) && break; sleep 0.1; done
sleep 0.5
[[ ! -e "$work/restored" ]] || { echo "FAIL    watchdog ran too early"; exit 1; }
kill -9 "$pid"
for _ in {1..50}; do [[ -e "$work/restored" ]] && break; sleep 0.1; done
[[ -e "$work/restored" ]] && echo "ok      crash: normal sleep would be restored" || { echo "FAIL    crash"; exit 1; }
