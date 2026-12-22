#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
Scripts/check-version.sh "v$version" >/dev/null
for bad_tag in "$version" "v$version-beta" "v$version.1" "v$version-rc.1" "v$version"0; do
  if Scripts/check-version.sh "$bad_tag" >/dev/null 2>&1; then
    echo "Unexpectedly accepted $bad_tag" >&2
    exit 1
  fi
done
if SIGNING_IDENTITY=- Scripts/package.sh --release "v$version" >/dev/null 2>&1; then
  echo "Release accepted ad hoc signing" >&2
  exit 1
fi

./build.sh --universal
Scripts/package.sh --local
python3 -B Tests/installer.py "build/packages/local/AI-Usage-$version-universal-local.dmg"
cd build/packages/local
shasum -a 256 -c SHA256SUMS.txt
unzip -tq "AI-Usage-$version-universal-local.zip"
