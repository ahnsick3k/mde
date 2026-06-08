#!/usr/bin/env bash
# mde 루프 검증 게이트: 빌드 + 테스트.
# AI 에이전트가 변경 후 이 스크립트로 "통과/실패"를 판정하고 멈출 조건으로 삼는다.
# 통과(exit 0) = 루프 종료 신호. 실패(exit !=0) = 다시 수정.
set -euo pipefail

cd "$(dirname "$0")/.."

echo "▸ Generating Xcode project (xcodegen)…"
xcodegen generate

echo "▸ Building + testing (xcodebuild)…"
rm -rf build/TestResults.xcresult
xcodebuild test \
  -scheme mde \
  -destination 'platform=macOS' \
  -resultBundlePath build/TestResults.xcresult \
  | tail -40

echo "✅ Build + tests passed."
