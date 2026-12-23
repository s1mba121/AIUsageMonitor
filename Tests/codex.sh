#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -target "$(uname -m)-apple-macos14.0" Sources/Localization.swift \
  Sources/Codex/Codex{Executable,AppServerClient,Models,SessionReader}.swift \
  Tests/CodexTests.swift -o "$work/check"
"$work/check"
