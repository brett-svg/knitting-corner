#!/bin/zsh
# One UI test suite (or one test), never the whole set by default: each UI test launches
# and drives the app, so they take a while. Any single test is stopped after 60 seconds,
# and the whole run after LIMIT seconds (default 300).
#
#   ios/scripts/test-ui.sh StashUITests
#   ios/scripts/test-ui.sh EditYarnUITests/testDeleteFromDetail
#   ios/scripts/test-ui.sh all            # every UI test; before an App Store submission
set -uo pipefail
cd "$(dirname "$0")/.."
source scripts/capped.sh
target="${1:?Name a UI test suite, e.g. StashUITests, or 'all'}"
only=(-only-testing:KnitCornerUITests)
[[ "$target" != "all" ]] && only=(-only-testing:"KnitCornerUITests/$target")
LOG=build/test-ui.log
mkdir -p build
capped "${LIMIT:-300}" "UI tests ($target)" \
  xcodebuild test -project KnitCorner/KnitCorner.xcodeproj -scheme KnitCorner \
  -destination "platform=iOS Simulator,name=$SIM" $only \
  -test-timeouts-enabled YES -default-test-execution-time-allowance 60 \
  -maximum-test-execution-time-allowance 90 \
  -resultBundlePath "build/ui-$(date +%H%M%S).xcresult" > "$LOG" 2>&1
rc=$?
grep -E "Test Case .* (passed|failed)|error:|Executed|exceeded" "$LOG" | tail -30
echo "Full log: ios/$LOG · screenshots: ios/build/ui-*.xcresult"
exit $rc
