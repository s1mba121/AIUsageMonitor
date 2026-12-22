#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp Info.plist "$work"
cd "$work"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
build=$(plutil -extract CFBundleVersion raw Info.plist)
mkdir -p build/packages/release
zip="build/packages/release/AI-Usage-$version-universal.zip"
echo "Test payload" > "$zip"
umask 077
swift - <<'SWIFT'
import Foundation
import CryptoKit
let key = Curve25519.Signing.PrivateKey()
try key.rawRepresentation.base64EncodedData().write(to: URL(fileURLWithPath: "test-key"))
try key.publicKey.rawRepresentation.base64EncodedData().write(to: URL(fileURLWithPath: "test-public"))
SWIFT
export SPARKLE_PRIVATE_KEY="$(cat test-key)"
if swift "$root/Tools/Appcast.swift" --validate 2>/dev/null; then
  echo "Accepted a mismatched update key" >&2
  exit 1
fi
plutil -replace SUPublicEDKey -string "$(cat test-public)" Info.plist
swift "$root/Tools/Appcast.swift"
python3 - "$version" "$build" "$zip" <<'PY'
import base64, sys, pathlib, xml.etree.ElementTree as ET
version, build, archive = sys.argv[1:]
file = pathlib.Path(archive)
item = ET.parse(file.with_name('appcast.xml')).find('channel/item')
ns = '{http://www.andymatuschak.org/xml-namespaces/sparkle}'
assert item.findtext(ns+'version') == build
assert item.findtext(ns+'shortVersionString') == version
enclosure = item.find('enclosure')
assert enclosure.get('url') == f'https://github.com/s1mba121/AIUsageMonitor/releases/download/v{version}/{file.name}'
assert int(enclosure.get('length')) == file.stat().st_size
assert len(base64.b64decode(enclosure.get(ns+'edSignature'), validate=True)) == 64
print('Validated Sparkle feed and signing key checks')
PY
