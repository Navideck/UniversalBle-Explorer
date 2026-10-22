#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

# A leftover app from a previous run would be activated instead of the new one.
pkill -f "UniversalBle Explorer.app/Contents/MacOS/UniversalBle Explorer" \
  2>/dev/null || true

# macOS pauses vsync for occluded windows, which stalls tester.pump and leaves
# the run hanging with no screenshots. Keep the test app frontmost while the
# integration test is driving it.
(
  while true; do
    osascript -e 'tell application "UniversalBle Explorer" to activate' \
      >/dev/null 2>&1 || true
    sleep 1
  done
) &
ACTIVATOR=$!

cleanup() {
  kill "$ACTIVATOR" 2>/dev/null || true
  wait "$ACTIVATOR" 2>/dev/null || true
  pkill -f "UniversalBle Explorer.app/Contents/MacOS/UniversalBle Explorer" \
    2>/dev/null || true
}
trap cleanup EXIT

flutter drive -t integration_test/screenshot.dart -d macos
