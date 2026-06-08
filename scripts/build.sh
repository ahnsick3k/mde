#!/usr/bin/env bash
# mde 빌드 게이트 (테스트 없이 컴파일만 빠르게 확인).
set -euo pipefail

cd "$(dirname "$0")/.."

echo "▸ Generating Xcode project (xcodegen)…"
xcodegen generate

echo "▸ Building (xcodebuild)…"
xcodebuild build \
  -scheme mde \
  -destination 'platform=macOS' \
  | tail -20

echo "✅ Build succeeded."
