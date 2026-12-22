#!/bin/bash
set -euo pipefail
version=2.11.0
checksum=f5328479d1cc4474e22ee872b4bba05f1db736490aedf9edfa50cf07f98a6c15
root="$PWD/build/sparkle-$version"
repo=https://github.com/sparkle-project/Sparkle
mkdir -p "$root"
cd "$root"
if [[ ! -s Sparkle.zip ]]; then
  curl -fsSL --retry 3 "$repo/releases/download/$version/Sparkle-for-Swift-Package-Manager.zip" -o Sparkle.zip.tmp
  mv Sparkle.zip.tmp Sparkle.zip
fi
echo "$checksum  Sparkle.zip" | shasum -a 256 -c - >&2
if [[ ! -s LICENSE ]]; then
  curl -fsSL --retry 3 "https://raw.githubusercontent.com/sparkle-project/Sparkle/$version/LICENSE" -o LICENSE.tmp
  mv LICENSE.tmp LICENSE
fi
rm -rf "$root/sdk"
ditto -x -k Sparkle.zip sdk
framework=$(find "$root/sdk" -name Sparkle.framework -type d ! -path "*/__MACOSX/*" -print -quit)
test -n "$framework"
xcrun lipo "$framework/Sparkle" -verify_arch arm64 x86_64
cp LICENSE "$1"
echo "$framework"
