#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="AI Usage"
EXECUTABLE="AIUsage"
APP="build/${APP_NAME}.app"
ARCH="$(uname -m)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -parse-as-library \
  -target "${ARCH}-apple-macos14.0" \
  Sources/*.swift Sources/Cursor/*.swift Sources/Codex/*.swift \
  -o "$APP/Contents/MacOS/$EXECUTABLE" \
  -framework SwiftUI \
  -framework AppKit \
  -framework Security \
  -framework LocalAuthentication \
  -framework ServiceManagement \
  -lsqlite3

swiftc -target "${ARCH}-apple-macos14.0" Sources/AppIcon.swift Tools/RenderIcon.swift -o build/render-icon
build/render-icon "$APP/Contents/Resources/AppIcon.icns"

cp Resources/*.svg Resources/LobeIcons-LICENSE.txt "$APP/Contents/Resources/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "Built: $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x "$EXECUTABLE" 2>/dev/null || true
  rm -rf "/Applications/${APP_NAME}.app"
  cp -R "$APP" "/Applications/${APP_NAME}.app"
  open "/Applications/${APP_NAME}.app"
  echo "Installed: /Applications/${APP_NAME}.app"
fi
