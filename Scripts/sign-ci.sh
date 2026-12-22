#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_OS:-}" == macOS ]] || {
  echo "This entry point is only for GitHub-hosted macOS runners." >&2
  exit 2
}
Scripts/check-version.sh "${GITHUB_REF_NAME:?}" >/dev/null
: "${DEVELOPER_ID_P12_BASE64:?}" "${DEVELOPER_ID_P12_PASSWORD:?}"
: "${ASC_KEY_BASE64:?}" "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}"

umask 077
private=$(mktemp -d "$RUNNER_TEMP/aiusage-sign.XXXXXX")
export SIGNING_KEYCHAIN="$private/release.keychain-db"
export ASC_KEY_FILE="$private/AuthKey.p8"
cleanup() {
  if [[ -f "$SIGNING_KEYCHAIN" ]]; then
    security delete-keychain "$SIGNING_KEYCHAIN" || echo "Could not delete temporary keychain" >&2
  fi
  rm -rf "$private"
}
trap cleanup EXIT

printf %s "$DEVELOPER_ID_P12_BASE64" | base64 -D > "$private/certificate.p12"
printf %s "$ASC_KEY_BASE64" | base64 -D > "$ASC_KEY_FILE"
unset DEVELOPER_ID_P12_BASE64 ASC_KEY_BASE64

password=$(openssl rand -hex 32)
security create-keychain -p "$password" "$SIGNING_KEYCHAIN"
security set-keychain-settings -lut 7200 "$SIGNING_KEYCHAIN"
security unlock-keychain -p "$password" "$SIGNING_KEYCHAIN"
security import "$private/certificate.p12" -k "$SIGNING_KEYCHAIN" -P "$DEVELOPER_ID_P12_PASSWORD" -T /usr/bin/codesign
unset DEVELOPER_ID_P12_PASSWORD
rm "$private/certificate.p12"
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$SIGNING_KEYCHAIN" >/dev/null
unset password

umask 022
Scripts/package.sh --release "$GITHUB_REF_NAME"
