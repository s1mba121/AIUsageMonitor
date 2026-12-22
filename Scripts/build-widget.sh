#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

out=$1
shift
widget="$out/AI Usage.app/Contents/PlugIns/AIUsageWidget.appex"
contents="$widget/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp Widget/Info.plist "$contents/Info.plist"
for key in CFBundleShortVersionString CFBundleVersion; do
  plutil -insert "$key" -string "$(plutil -extract "$key" raw Info.plist)" "$contents/Info.plist"
done
cp Resources/{cursor,codex}.svg Resources/LobeIcons-LICENSE.txt "$contents/Resources/"
cp -R Resources/*.lproj "$contents/Resources/"
slices=()
for arch in "$@"; do
  swiftc -O -parse-as-library -application-extension -target "$arch-apple-macos14.0" \
    -Xlinker -e -Xlinker _NSExtensionMain \
    Sources/WidgetSnapshot.swift Sources/Localization.swift Widget/*.swift \
    -framework WidgetKit -framework SwiftUI -o "$out/widget-$arch"
  slices+=("$out/widget-$arch")
done
binary="$contents/MacOS/AIUsageWidget"
if [[ $# -eq 1 ]]; then
  cp "${slices[0]}" "$binary"
else
  xcrun lipo -create "${slices[@]}" -output "$binary"
fi
xcrun lipo "$binary" -verify_arch "$@"
codesign --force --sign - --entitlements Widget/Widget.entitlements "$widget"
