#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/Preview.app/Contents/Resources
cp Info.plist build/Preview.app/Contents/
cp Resources/AppIcon.icns build/Preview.app/Contents/Resources/
cp Resources/*.svg build/
cp -R Resources/*.lproj build/
swiftc -D PREVIEWS -target "$(uname -m)-apple-macos14.0" \
    Widget/UsageWidgetView.swift Sources/{WidgetSnapshot,ProviderContract,ProviderIcons,AppWindows,SettingsView,ServiceSettings,WidgetSettings,PrivacySettings,AlertRules,AlertSettings,UsageAlerts,Updates,InstallerCleanup,Localization,MenuBarLabels,MenuBarController,MenuBarPopoverPresenter,MenuBarSettings,AppSettings,LimitRow,RootPopover,ActivityPoint,Shared,UsageBreakdown}.swift \
    Sources/*/*Models.swift Sources/Claude/Claude{Statusline,History}.swift Tests/ClaudeHistoryTests.swift Sources/*/*UsagePanel.swift Tests/MenuBarTests.swift Tests/PopoverTests.swift Tests/WidgetTests.swift Tests/AlertTests.swift Tests/InstallerCleanupTests.swift Tests/Previews.swift -o build/previews
build/previews "$@"