#!/usr/bin/env bash
# Developer ID 서명, Apple 공증 및 티켓 staple.
set -euo pipefail

cd "$(dirname "$0")/.."

for variable in DEVELOPER_ID_APPLICATION APPLE_ID APPLE_TEAM_ID APPLE_APP_SPECIFIC_PASSWORD; do
  if [[ -z "${!variable:-}" ]]; then
    echo "Error: $variable environment variable is required." >&2
    exit 1
  fi
done

if [[ $# -ne 1 || ! -d "$1" || "$1" != *.app ]]; then
  echo "Usage: $0 /path/to/MDE.app" >&2
  exit 1
fi
app_path="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
temp_dir="$(mktemp -d "${TMPDIR:-/tmp}/mde-notarize.XXXXXX")"
trap 'rm -rf "$temp_dir"' EXIT

echo "▸ Signing application (Developer ID, hardened runtime)…"
codesign --force --deep --sign "$DEVELOPER_ID_APPLICATION" --options runtime --timestamp "$app_path"
codesign --verify --deep --strict --verbose=2 "$app_path"

echo "▸ Submitting application for notarization…"
ditto -c -k --keepParent "$app_path" "$temp_dir/MDE.zip"
xcrun notarytool submit "$temp_dir/MDE.zip" --wait \
  --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_SPECIFIC_PASSWORD"

echo "▸ Stapling and validating ticket…"
xcrun stapler staple "$app_path"
xcrun stapler validate "$app_path"
echo "✅ Signing and notarization succeeded."
