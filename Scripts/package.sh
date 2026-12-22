#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
case "${1:-}" in
  --local) mode=local ;;
  --release) mode=release ;;
  *) echo "Usage: $0 --local | --release vX.Y.Z" >&2; exit 2 ;;
esac

if [[ "$mode" == release ]]; then
  Scripts/check-version.sh "${2:?Missing release tag}" >/dev/null
  if [[ -z "${SIGNING_IDENTITY:-}" ]]; then
    echo "Looking up Developer ID Application identity"
    SIGNING_IDENTITY=$(security find-identity -v -p codesigning ${SIGNING_KEYCHAIN:+"$SIGNING_KEYCHAIN"} |
      awk '/"Developer ID Application: / { print $2 }')
  fi
  if [[ ! "$SIGNING_IDENTITY" =~ ^[[:xdigit:]]{40}$ ]]; then
    echo "Expected one Developer ID Application identity. Set SIGNING_IDENTITY to its fingerprint if needed." >&2
    exit 1
  fi
  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    notary_args=(--keychain-profile "$NOTARY_PROFILE")
  else
    notary_args=(--key "${ASC_KEY_FILE:?}" --key-id "${ASC_KEY_ID:?}" --issuer "${ASC_ISSUER_ID:?}")
  fi
fi

out="$PWD/build/packages/$mode"
base="AI-Usage-$version-universal"
if [[ "$mode" == local ]]; then base="$base-local"; fi
mkdir -p "$out"
work=$(mktemp -d "$PWD/build/packaging.XXXXXX")
mount="$work/mount"
mounted=false
cleanup() {
  if [[ "$mounted" == true ]]; then
    hdiutil detach "$mount" || return 1
  fi
  rm -rf "$work"
}
trap cleanup EXIT

app="$work/AI Usage.app"
zip="$work/$base.zip"
dmg="$work/$base.dmg"
ditto "build/universal/AI Usage.app" "$app"
cmp Info.plist "$app/Contents/Info.plist"

verify_app() {
  local bundle="$1"
  codesign --verify --deep --strict --all-architectures "$bundle"
  xcrun lipo "$bundle/Contents/MacOS/AIUsage" -verify_arch x86_64 arm64
  local widget="$bundle/Contents/PlugIns/AIUsageWidget.appex"
  xcrun lipo "$widget/Contents/MacOS/AIUsageWidget" -verify_arch x86_64 arm64
  for lang in en ru; do
    cmp "Resources/$lang.lproj/Localizable.strings" "$bundle/Contents/Resources/$lang.lproj/Localizable.strings"
  done
  cmp Resources/AppIcon.icns "$bundle/Contents/Resources/AppIcon.icns"
  if [[ "$mode" == release ]]; then
    xcrun stapler validate "$bundle"
    spctl --assess --type execute --verbose=2 "$bundle"
  fi
}

notarize() {
  local upload="$1" target="$2"
  local result="$work/notary.json"
  echo "Submitting $(basename "$upload") for notarization"
  if ! xcrun notarytool submit "$upload" "${notary_args[@]}" --wait --timeout 30m --output-format json > "$result"; then
    cat "$result" >&2
    exit 1
  fi
  cat "$result"
  if [[ "$(plutil -extract status raw "$result")" != Accepted ]]; then
    xcrun notarytool log "$(plutil -extract id raw "$result")" "${notary_args[@]}"
    exit 1
  fi
  xcrun stapler staple "$target"
  xcrun stapler validate "$target"
}

if [[ "$mode" == release ]]; then
  signing_options=(--timestamp --sign "$SIGNING_IDENTITY")
  if [[ -n "${SIGNING_KEYCHAIN:-}" ]]; then signing_options+=(--keychain "$SIGNING_KEYCHAIN"); fi
  Scripts/sign-sparkle.sh "$app" "${signing_options[@]}"
  sign=(codesign --force "${signing_options[@]}")
  echo "Signing widget extension"
  "${sign[@]}" --options runtime --entitlements Widget/Widget.entitlements "$app/Contents/PlugIns/AIUsageWidget.appex"
  echo "Signing universal app"
  "${sign[@]}" --options runtime --entitlements Packaging/App.entitlements "$app"
  codesign --verify --deep --strict --all-architectures "$app"
  python3 Tests/widget_bundle.py "$app" --release
  identity=$(codesign --display --verbose=4 "$app" 2>&1)
  grep -F 'Authority=Developer ID Application:' <<< "$identity"
  grep -F 'runtime' <<< "$identity"
  grep -F 'Timestamp=' <<< "$identity"
  ditto -c -k --sequesterRsrc --keepParent "$app" "$work/submission.zip"
  notarize "$work/submission.zip" "$app"
fi
verify_app "$app"

# ZIP files cannot carry a stapled ticket. Archive the app again after stapling.
ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"
ditto -x -k "$zip" "$work/extracted"
verify_app "$work/extracted/AI Usage.app"

volume="$work/volume"
mkdir "$volume"
ditto "$app" "$volume/AI Usage.app"
ln -s /Applications "$volume/Applications"
cp "$app/Contents/Resources/AppIcon.icns" "$volume/.VolumeIcon.icns"
xcrun SetFile -a C "$volume"
python3 Scripts/installer.py "$volume" "$work/base.dmg"
hdiutil convert -quiet "$work/base.dmg" -format UDZO -o "$dmg"

if [[ "$mode" == release ]]; then
  python3 -B Tests/installer.py "$dmg" "$volume/AI Usage.app"
  echo "Signing disk image"
  "${sign[@]}" "$dmg"
  notarize "$dmg" "$dmg"
  codesign --verify --strict "$dmg"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg"
fi
hdiutil verify "$dmg"

if [[ "$mode" == release ]]; then
  mkdir "$mount"
  hdiutil attach -nobrowse -readonly -mountpoint "$mount" "$dmg"
  mounted=true
  verify_app "$mount/AI Usage.app"
  test "$(readlink "$mount/Applications")" = /Applications
  cmp "$volume/.DS_Store" "$mount/.DS_Store"
  cmp Packaging/Installer.tiff "$mount/.background.tiff"
  hdiutil detach "$mount"
  mounted=false
fi

(
  cd "$work"
  shasum -a 256 "$base.dmg" "$base.zip" > SHA256SUMS.txt
  shasum -a 256 -c SHA256SUMS.txt
)
mv "$dmg" "$zip" "$work/SHA256SUMS.txt" "$out/"
echo "Packages: $out"
