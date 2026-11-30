#!/bin/zsh
# Unit tests only (Swift Testing, KnitCornerTests). About 10 seconds once built; the run is
# killed after 120 seconds, since anything that slow is a hang (see Deadline.swift).
set -uo pipefail
cd "$(dirname "$0")/.."
source scripts/capped.sh
LOG=build/test-unit.log
mkdir -p build
capped "${LIMIT:-120}" "Unit tests" \
  xcodebuild test -project KnitCorner/KnitCorner.xcodeproj -scheme KnitCorner \
  -destination "platform=iOS Simulator,name=$SIM" -only-testing:KnitCornerTests > "$LOG" 2>&1
rc=$?
grep -E "Test run with|✘|error:|BUILD FAILED|skipped:" "$LOG" | grep -v "^20" | head -40
echo "Full log: ios/$LOG"
exit $rc
