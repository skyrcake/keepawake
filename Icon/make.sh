#!/bin/bash
# Draws Icon/KeepAwake.icns again. Run it after a change to the can.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/can.iconset"
swiftc Sources/CanIcon.swift Icon/main.swift -o "$work/draw"
"$work/draw" "$work/can.iconset"
iconutil -c icns "$work/can.iconset" -o Icon/KeepAwake.icns
