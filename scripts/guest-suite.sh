#!/usr/bin/env bash
#
# One Tilebreak XCTest suite (ios | ipad | ui | ui-ipad) in the silent QA guest, for Soren.
# On the owner's Mac this hands itself to gate-in-guest, which syncs the repo to the guest and
# runs this same script there; simulators never boot on the host. GATE_LOCAL=1 runs it here.
set -euo pipefail

if [[ -z "${GATE_IN_GUEST:-}" && -z "${GATE_LOCAL:-}" ]]; then
    [ -x "$HOME/.local/bin/gate-in-guest" ] || { echo "no gate-in-guest helper; not running simulators here (GATE_LOCAL=1 to force)"; exit 2; }
    # The guest has no xcodegen: regenerate the project here (no build, no tests).
    ( cd "$(dirname "$0")/.." && xcodegen generate >/dev/null )
    exec "$HOME/.local/bin/gate-in-guest" "$0" "$@"
fi

export PATH="/opt/homebrew/bin:$PATH"
SUITE="${1:?usage: guest-suite.sh ios|ipad|ui|ui-ipad}"
case "$SUITE" in
    ios)     MODEL="iPhone 17 Pro";         TARGET=TilebreakTests ;;
    ipad)    MODEL="iPad Pro 13-inch (M5)"; TARGET=TilebreakTests ;;
    ui)      MODEL="iPhone 17 Pro";         TARGET=TilebreakUITests ;;
    ui-ipad) MODEL="iPad Pro 13-inch (M5)"; TARGET=TilebreakUITests ;;
    *) echo "unknown suite $SUITE"; exit 2 ;;
esac

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# Build output goes on the guest's data disk when it has one.
B="${TMPDIR:-/tmp}/tilebreak-gate"
[ -d /Volumes/QA/tmp ] && B=/Volumes/QA/tmp/tilebreak-gate
mkdir -p "$B/tmp"
export TMPDIR="$B/tmp/"
cd "$ROOT"
if command -v xcodegen >/dev/null 2>&1; then xcodegen generate >/dev/null; fi

# A fresh simulator of the suite's device type, removed afterwards.
SIM="$(xcrun simctl create "Tilebreak gate $SUITE" "$MODEL")"
trap 'xcrun simctl shutdown "$SIM" >/dev/null 2>&1; xcrun simctl delete "$SIM" >/dev/null 2>&1' EXIT
xcrun simctl bootstatus "$SIM" -b >/dev/null

LOG="$B/$SUITE.log"
RESULT="$B/$SUITE.xcresult"
rm -rf "$RESULT"
rc=0
xcodebuild test -project Tilebreak.xcodeproj -scheme Tilebreak \
    -destination "platform=iOS Simulator,id=$SIM" \
    -only-testing:"$TARGET" -parallel-testing-enabled NO \
    -skipPackagePluginValidation -skipMacroValidation -collect-test-diagnostics never \
    CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= \
    -derivedDataPath "$B/dd" -clonedSourcePackagesDirPath "$B/spm" -resultBundlePath "$RESULT" \
    > "$LOG" 2>&1 || rc=$?

passed=$(grep -cE "^Test Case .*' passed" "$LOG" || true)
failed=$(grep -cE "^Test Case .*' failed" "$LOG" || true)
# Tests that declined to run. Only the iPad-only rotation tests may, and only on the iPhone.
notrun="$(grep -E "^Test Case .*' skipped" "$LOG" | sed -E "s/^Test Case '-\[([^]]*)\].*/\1/" || true)"
unexpected="$notrun"
[ "$SUITE" = ui ] && unexpected="$(printf '%s\n' "$notrun" | grep -v '\.IPadTests ' || true)"

echo "$SUITE on $MODEL: $passed passed, $failed failed"
[ -n "$notrun" ] && printf 'iPad-only or not applicable here: %s\n' "$(printf '%s' "$notrun" | tr '\n' ';')"
if [ "$rc" -ne 0 ] || [ "$failed" -ne 0 ]; then
    grep -E "error:|^Test Case .*' failed|\*\* TEST|✘" "$LOG" | sort -u | head -40 | cut -c1-300
    echo "Executed $((passed + failed)) tests, with $failed failures (xcodebuild exit $rc)"
    exit 1
fi
if [ "$passed" -eq 0 ] || [ -n "$unexpected" ]; then
    echo "FAIL: ${unexpected:+tests that must run did not: $unexpected}${unexpected:-no test ran}"
    exit 1
fi
echo "Executed $passed tests, with 0 failures"
rm -rf "$RESULT"
