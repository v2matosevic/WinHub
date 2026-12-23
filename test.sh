#!/usr/bin/env bash
# Checks for WinHub's pure logic. Needs only Command Line Tools.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$(mktemp -d "${TMPDIR:-/tmp}/winhub-tests.XXXXXX")"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 5 \
  "$ROOT/Sources/WinHub/Snap/WindowMatcher.swift" \
  "$ROOT/Sources/WinHub/Notch/OverlapBuffer.swift" \
  "$ROOT/Sources/WinHub/Switcher/SwitcherOrder.swift" \
  "$ROOT/Tests/CoreTests.swift" \
  -o "$OUT/tests"
"$OUT/tests"
