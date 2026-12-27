#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -target "$(uname -m)-apple-macos14.0" Sources/{SessionHistory,Localization,JSONLReader,AppSettings,WidgetSnapshot}.swift Widget/WidgetDesign.swift \
  Sources/Claude/Claude{Models,SessionReader,Statusline,Archive}.swift \
  Sources/Cursor/Cursor{APIClient,TokenProvider,Models}.swift \
  Tests/{SessionTests,ProviderTests}.swift \
  Sources/Codex/Codex{Executable,AppServerClient,Models,SessionReader}.swift \
  Tests/CodexTests.swift -o "$work/check"
CURSOR_USAGE_TOKEN=fixture "$work/check"
