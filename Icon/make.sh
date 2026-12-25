#!/bin/bash
# Draws KeepAwake.icns and KeepAwake.png again. Run it after a change to main.swift or to the wings.
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/can.iconset"
swiftc ../Sources/CanIcon.swift main.swift -o "$work/draw"
"$work/draw" "$work/can.iconset"
iconutil -c icns "$work/can.iconset" -o KeepAwake.icns
cp "$work/can.iconset/icon_256x256.png" KeepAwake.png
