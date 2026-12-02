#!/bin/zsh
# Records the App Review walkthrough (KnitCornerUITests/AppReviewWalkthrough) on a connected,
# unlocked iPhone, then copies the screen recording out of the test results.
#
#   ios/scripts/record-walkthrough.sh            # first connected iPhone
#   DEVICE=<udid> ios/scripts/record-walkthrough.sh
#
# Output: ios/build/walkthrough.mp4. Passwords come from ios/build/.demo-pass and .recording-pass (not in git).
set -uo pipefail
cd "$(dirname "$0")/.."
source scripts/capped.sh
DEVICE="${DEVICE:-$(xcrun devicectl list devices 2>/dev/null | awk '/physical/ && /connected/ {for (i=1;i<=NF;i++) if ($i ~ /^[0-9A-F]{8}-[0-9A-F]{16}$/) print $i; exit}')}"
[[ -n "$DEVICE" ]] || { echo "No connected iPhone found." >&2; exit 1; }
RESULT="build/walkthrough-$(date +%H%M%S).xcresult"
TEST_RUNNER_REVIEW_DEMO_PASSWORD="$(cat build/.demo-pass)" \
TEST_RUNNER_RECORDING_PASSWORD="$(cat build/.recording-pass)" \
capped 900 "Walkthrough" xcodebuild test -project KnitCorner/KnitCorner.xcodeproj -scheme KnitCorner \
  -destination "id=$DEVICE" -only-testing:KnitCornerUITests/AppReviewWalkthrough \
  -allowProvisioningUpdates -resultBundlePath "$RESULT" > build/walkthrough.log 2>&1
rc=$?
grep -E "Test Case .*(passed|failed)|error:" build/walkthrough.log | tail -5
rm -rf build/walkthrough-attachments && mkdir -p build/walkthrough-attachments
xcrun xcresulttool export attachments --path "$RESULT" --output-path build/walkthrough-attachments >/dev/null 2>&1
VIDEO=$(ls -S build/walkthrough-attachments/*.mp4 2>/dev/null | head -1)
if [[ -n "$VIDEO" ]]; then
  cp "$VIDEO" build/walkthrough.mp4
  echo "Video: ios/build/walkthrough.mp4"
else
  echo "No screen recording found in $RESULT" >&2
fi
exit $rc
