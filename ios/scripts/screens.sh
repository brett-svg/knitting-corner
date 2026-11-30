#!/bin/zsh
# Screenshots of each tab with sample data, without UI tests: builds once, then launches the
# app on each tab and saves a PNG. About 5 seconds per screen.
#
#   ios/scripts/screens.sh                    # every tab, light mode
#   ios/scripts/screens.sh dark               # dark mode
#   ios/scripts/screens.sh light xxxl         # largest accessibility text size
#   TABS="projects patterns" ios/scripts/screens.sh
#
# Output: ios/screens/<tab>-<appearance>[-xxxl].png (git-ignored).
set -euo pipefail
cd "$(dirname "$0")/.."
APPEARANCE="${1:-light}"
SIZE="${2:-}"
SIM="${SIM:-iPhone 18 Pro}"
TABS=(${=TABS:-home stash projects patterns tools})
source scripts/capped.sh

# Same build folder as the test scripts, so an earlier build is reused.
capped 300 "Build" xcodebuild build -project KnitCorner/KnitCorner.xcodeproj -scheme KnitCorner -quiet \
  -destination "platform=iOS Simulator,name=$SIM"
APP=$(xcodebuild -project KnitCorner/KnitCorner.xcodeproj -scheme KnitCorner -showBuildSettings \
  -destination "platform=iOS Simulator,name=$SIM" 2>/dev/null \
  | awk -F' = ' '/ BUILT_PRODUCTS_DIR /{print $2}')/KnitCorner.app

xcrun simctl boot "$SIM" 2>/dev/null || true
xcrun simctl ui "$SIM" appearance "$APPEARANCE"
xcrun simctl install "$SIM" "$APP"
mkdir -p screens

EXTRA=()
if [[ "$SIZE" == "xxxl" ]]; then
  EXTRA=(-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL)
fi

for tab in $TABS; do
  xcrun simctl terminate "$SIM" "$BUNDLE" 2>/dev/null || true
  capped 30 "Launch $tab" xcrun simctl launch "$SIM" "$BUNDLE" -uiTestSignedIn -startTab "$tab" $EXTRA >/dev/null || continue
  sleep 3   # let the fake server reply and images settle
  out="screens/$tab-$APPEARANCE${SIZE:+-$SIZE}.png"
  capped 20 "Screenshot $tab" xcrun simctl io "$SIM" screenshot "$out" >/dev/null 2>&1 || continue
  echo "$out"
done
