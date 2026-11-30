# Shared by the test scripts: run a command with a hard time limit, so a hang ends quickly
# instead of blocking for minutes. Usage: capped <seconds> <label> <command...>
SIM="${SIM:-iPhone 18 Pro}"
BUNDLE=com.brettmeadors.KnitCorner

capped() {
  local seconds=$1 label=$2; shift 2
  # perl's alarm kills the command when time is up (macOS has no `timeout`).
  perl -e 'alarm shift; exec @ARGV' "$seconds" "$@"
  local code=$?
  (( code == 0 )) && return 0
  if (( code == 142 )); then
    echo "⏱  $label hung: stopped after ${seconds}s." >&2
    # Clear what a hung run leaves behind, so the next run starts clean.
    pkill -f "xcodebuild.*KnitCorner" 2>/dev/null || true
    xcrun simctl terminate "$SIM" "$BUNDLE" 2>/dev/null || true
    xcrun simctl terminate "$SIM" "$BUNDLE.xctrunner" 2>/dev/null || true
  fi
  return $code
}
