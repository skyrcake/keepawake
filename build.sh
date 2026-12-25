#!/bin/bash
# Builds build/KeepAwake.app with a local (ad hoc) signature.
set -euo pipefail
cd "$(dirname "$0")"

app="build/KeepAwake.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Icon/KeepAwake.icns "$app/Contents/Resources/"
swiftc -O -target arm64-apple-macos26.0 Sources/*.swift App/main.swift -o "$app/Contents/MacOS/KeepAwake"
# The identifier keeps the first name of the app: the permission, the login item and the settings depend on it.
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>local.sleepless</string>
  <key>CFBundleName</key><string>KeepAwake</string>
  <key>CFBundleExecutable</key><string>KeepAwake</string>
  <key>CFBundleIconFile</key><string>KeepAwake</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
