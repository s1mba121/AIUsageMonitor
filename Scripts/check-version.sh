#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

tag=${1:?Expected a tag such as v1.0.0}
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
build=$(plutil -extract CFBundleVersion raw Info.plist)
if [[ ! "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ || "$tag" != "v$version" || ! "$build" =~ ^[1-9][0-9]*$ ]]; then
  echo "Tag $tag does not match version $version (build $build)" >&2
  exit 1
fi

windows=$(sed -n 's|.*<Version>\([^<]*\)</Version>.*|\1|p' Windows/Directory.Build.props)
if [[ "$windows" != "$version" ]]; then
  echo "Windows $windows does not match macOS $version" >&2
  exit 1
fi

manifest=$(python3 -c 'import xml.etree.ElementTree as ET
print(ET.parse("Windows/AIUsage.Windows/Package.appxmanifest").find("{*}Identity").get("Version"))')
if [[ "$manifest" != "$version.0" ]]; then
  echo "Store manifest $manifest does not match $version.0" >&2
  exit 1
fi

awk -v heading="## $version" '
  /^## / { selected = ($0 == heading); next }
  selected { print; if (NF) found = 1 }
  END { if (!found) { print "Missing release notes for " heading > "/dev/stderr"; exit 1 } }
' CHANGELOG.md
