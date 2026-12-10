#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
DESTINATION="${VIVYSHOT_XCODE_DESTINATION:-platform=macOS}"

echo "Running VivyShot repo rule lint..."
"$SCRIPT_DIR/lint-repo-rules.sh"

echo "Running VivyShot test gate..."
cd "$ROOT_DIR"
xcodebuild \
  -project VivyShot.xcodeproj \
  -scheme VivyShot \
  -destination "$DESTINATION" \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES \
  test

echo "Test gate passed."
