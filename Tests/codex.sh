#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -target "$(uname -m)-apple-macos14.0" Sources/Localization.swift Sources/JSONLReader.swift Sources/Claude/Claude{Models,SessionReader,Statusline}.swift Tests/SessionTests.swift \
  Sources/Codex/Codex{Executable,AppServerClient,Models,SessionReader}.swift \
  Tests/CodexTests.swift -o "$work/check"
CURSOR_USAGE_TOKEN=fixture "$work/check"
