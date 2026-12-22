#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -target "$(uname -m)-apple-macos14.0" \
    Sources/{AppIcon,AppSettings,LimitCard,RootPopover,Shared,UsageBreakdown}.swift \
    Sources/*/*Models.swift Sources/*/*UsagePanel.swift Tests/Previews.swift -o build/previews
build/previews
