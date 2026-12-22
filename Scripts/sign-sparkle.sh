#!/bin/bash
set -euo pipefail
app=$1
shift
sign=(codesign --force --options runtime "$@")
echo "Signing Sparkle helpers"
framework="$app/Contents/Frameworks/Sparkle.framework"
helpers="$framework/Versions/B"
"${sign[@]}" "$helpers/XPCServices/Installer.xpc"
"${sign[@]}" --preserve-metadata=entitlements "$helpers/XPCServices/Downloader.xpc"
"${sign[@]}" "$helpers/Autoupdate"
"${sign[@]}" "$helpers/Updater.app"
"${sign[@]}" "$framework"
