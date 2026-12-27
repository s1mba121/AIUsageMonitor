#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="AI Usage"
EXECUTABLE="AIUsage"
ARCH="$(uname -m)"
OUT=build
case "${1:-}" in
  --universal) OUT=build/universal ;;
  ""|--install) ;;
  *) echo "Usage: $0 [--universal|--install]" >&2; exit 2 ;;
esac
APP="$OUT/${APP_NAME}.app"
BIN="$APP/Contents/MacOS/$EXECUTABLE"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

SPARKLE=$(Scripts/sparkle.sh "$PWD/$APP/Contents/Resources/Sparkle-LICENSE.txt")
mkdir -p "$APP/Contents/Frameworks"
ditto "$SPARKLE" "$APP/Contents/Frameworks/Sparkle.framework"

compile() {
  swiftc -O -parse-as-library \
    -target "$1-apple-macos14.0" \
    Widget/WidgetDesign.swift Widget/UsageWidgetView.swift Sources/*.swift Sources/Cursor/*.swift Sources/Codex/*.swift Sources/Claude/*.swift \
    -o "$2" \
    -F "$(dirname "$SPARKLE")" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    -framework SwiftUI -framework AppKit -framework Security \
    -framework LocalAuthentication -framework ServiceManagement -lsqlite3
}

if [[ "${1:-}" == --universal ]]; then
  Scripts/build-widget.sh "$OUT" arm64 x86_64
  compile arm64 "$OUT/arm64"
  compile x86_64 "$OUT/x86_64"
  xcrun lipo -create "$OUT/arm64" "$OUT/x86_64" -output "$BIN"
  xcrun lipo "$BIN" -verify_arch arm64 x86_64
else
  Scripts/build-widget.sh "$OUT" "$ARCH"
  compile "$ARCH" "$BIN"
fi

cp LICENSE "$APP/Contents/Resources/AI-Usage-LICENSE.txt"
cp NOTICE.txt "$APP/Contents/Resources/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp Resources/*.svg Resources/LobeIcons-LICENSE.txt "$APP/Contents/Resources/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
cp Info.plist "$APP/Contents/Info.plist"
Scripts/sign-sparkle.sh "$APP" --sign -
codesign --force --sign - --entitlements Packaging/App.entitlements "$APP"
codesign --verify --deep --strict "$APP"

python3 Tests/widget_bundle.py "$APP"
echo "Built: $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x "$EXECUTABLE" 2>/dev/null || true
  rm -rf "/Applications/${APP_NAME}.app"
  cp -R "$APP" "/Applications/${APP_NAME}.app"
  open "/Applications/${APP_NAME}.app"
  echo "Installed: /Applications/${APP_NAME}.app"
fi
