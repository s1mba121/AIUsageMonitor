#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
cp Resources/*.svg build/
cp -R Resources/*.lproj build/
swiftc -target "$(uname -m)-apple-macos14.0" \
    Sources/{Localization,ProviderIcons,MenuBarLabels,AppSettings,LimitRow,RootPopover,Shared,UsageBreakdown}.swift \
    Sources/*/*Models.swift Sources/*/*UsagePanel.swift Tests/Previews.swift -o build/previews
build/previews "$@"
