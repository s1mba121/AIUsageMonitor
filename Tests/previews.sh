#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/Preview.app/Contents/Resources
cp Info.plist build/Preview.app/Contents/
cp Resources/AppIcon.icns build/Preview.app/Contents/Resources/
cp Resources/*.svg build/
cp -R Resources/*.lproj build/
swiftc -D PREVIEWS -target "$(uname -m)-apple-macos14.0" \
    Widget/UsageWidgetView.swift Sources/{WidgetSnapshot,AppWindows,UsageAlerts,Updates,InstallerCleanup,Localization,ProviderIcons,MenuBarLabels,AppSettings,LimitRow,RootPopover,Shared,UsageBreakdown}.swift \
    Sources/*/*Models.swift Sources/*/*UsagePanel.swift Tests/WidgetTests.swift Tests/AlertTests.swift Tests/InstallerCleanupTests.swift Tests/Previews.swift -o build/previews
build/previews "$@"
