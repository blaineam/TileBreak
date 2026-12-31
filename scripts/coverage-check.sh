#!/usr/bin/env bash
#
# Tilebreak app-logic coverage gate (ratchet).
#
# Regenerates the project from project.yml (xcodegen), runs the hermetic
# unit suite (TilebreakTests — no UI tests) with code coverage, computes
# APP-LOGIC line coverage, and FAILS (exit 1) if it drops below
# MIN_COVERAGE. Raise MIN_COVERAGE as coverage grows; never lower it.
#
# APP-LOGIC coverage = covered/executable lines over the app target,
# MINUS the explicit exclusions below. Exclusions are explicit by design —
# never silent:
#   - test bundles (TilebreakTests.xctest)
#   - UI/ and App/ SwiftUI view bodies (HomeView, GameView, SettingsView,
#     TutorialView, RootView, ...): their only coverage comes incidentally
#     from the test HOST app launching, which is nondeterministic
#     run-to-run — unusable under a ratchet, and not unit-testable logic
#   - Game/Scene/ (BoardScene, TileNode, ParticleEffects): SpriteKit
#     rendering nodes, exercised visually, not logic
#   - Themes/ (ClassicTileRenderer, TileFaceSet, Theme): CoreGraphics
#     tile-face drawing
#   - Game/Services/ (MusicEngine, SoundFX, Haptics, GameCenterService,
#     AudioSessionSetup, GameSettings): thin wrappers over AVFoundation /
#     GameKit / UIKit feedback — device-framework-bound
#   - generated code (*/DerivedSources/*, *GeneratedAssetSymbols*)
#   - shared packages (MillerKit, TetherKit, the vendored MillerSuite), which
#     are tested in their own right
# Everything in Game/Model, Game/Rules, Game/Scoring, and Persistence/
# COUNTS. Known counted gaps: HighScores.swift (0%, GameCenter-adjacent
# local store) and Tile.swift asset-name mapping (~21%).
#
# Skips cleanly (exit 0) when no iOS simulator runtime is available, so an
# archive-only pipeline stays green.
#
# Env:
#   MIN_COVERAGE   gate threshold, integer percent (default: ratchet below)

set -euo pipefail

# On the owner's Mac the simulator gate runs in the silent Tart guest, never on the host:
# gate-in-guest (~/.local/bin) syncs this repo to the guest and re-runs this very script there.
# GATE_LOCAL=1 forces a local run; CI / machines without the helper run locally as before.
if [[ -z "${GATE_IN_GUEST:-}" && -z "${GATE_LOCAL:-}" && -x "$HOME/.local/bin/gate-in-guest" ]]; then
  exec "$HOME/.local/bin/gate-in-guest" "$0" "$@"
fi

# ── The ratchet. Only raise, never lower. ──
# Measured 77.1% app-logic on 2026-06-11 (after GameStateTests lifted
# GameState 0% → 73% and ScoreEngine 0% → 100%), then 91.65% on
# 2026-10-05 after the persistence/game-flow/end-recorder suites. MIN sits
# ~2% under the measurement to absorb test-host-launch noise in
# Persistence files.
MIN_COVERAGE="${MIN_COVERAGE:-89}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCHEME="Tilebreak"
TEST_TARGET="TilebreakTests"
DD="/tmp/tilebreak-coverage-dd"
XCRESULT="/tmp/tilebreak-coverage-$$.xcresult"
# In the QA guest the build output belongs on the data disk.
if [[ -n "${GATE_IN_GUEST:-}" && -d /Volumes/QA/tmp ]]; then
  export TMPDIR=/Volumes/QA/tmp/tilebreak-gate/tmp/
  mkdir -p "$TMPDIR"
  DD=/Volumes/QA/tmp/tilebreak-gate/cov-dd
  XCRESULT="/Volumes/QA/tmp/tilebreak-gate/coverage-$$.xcresult"
fi

echo "=== Tilebreak app-logic coverage gate (min ${MIN_COVERAGE}%) ==="

# Prefer an iPhone simulator that is already booted (several sessions share
# this machine, and booting another one costs everyone); fall back to the
# first available iPhone. SIM_ID overrides both. Selected by UDID because
# simulator names are not unique (e.g. two "iPhone 17 Pro" devices).
pick_iphone() {
    grep -E '^\s+iPhone' | head -1 | grep -oE '\([0-9A-F-]{36}\)' | tr -d '()'  || true
}
SIM_ID="${SIM_ID:-$(xcrun simctl list devices booted available 2>/dev/null | pick_iphone)}"
SIM_ID="${SIM_ID:-$(xcrun simctl list devices available 2>/dev/null | pick_iphone)}"
if [ -z "$SIM_ID" ]; then
    echo "  no iOS simulator available → skipping coverage gate (exit 0)."
    exit 0
fi
echo "  simulator: $SIM_ID"

cd "$ROOT"
if command -v xcodegen >/dev/null 2>&1; then
    echo "  regenerating project (xcodegen)..."
    xcodegen generate > /dev/null
fi

rm -rf "$XCRESULT"
LOG="/tmp/tilebreak-coverage-$$.log"
if ! xcodebuild test \
        -project "Tilebreak.xcodeproj" \
        -scheme "$SCHEME" \
        -only-testing:"$TEST_TARGET" \
        -destination "platform=iOS Simulator,id=$SIM_ID" \
        -enableCodeCoverage YES \
        -parallel-testing-enabled NO \
        -derivedDataPath "$DD" \
        -resultBundlePath "$XCRESULT" \
        CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO \
        > "$LOG" 2>&1; then
    echo "  UNIT TESTS FAILED — log: $LOG"
    tail -30 "$LOG"
    exit 1
fi
echo "  unit suite passed."

xcrun xccov view --report --json "$XCRESULT" > "/tmp/tilebreak-coverage-$$.json"

python3 - "$MIN_COVERAGE" "/tmp/tilebreak-coverage-$$.json" << 'PYEOF'
import json, fnmatch, sys
min_cov = float(sys.argv[1])
d = json.load(open(sys.argv[2]))
EXCLUDE = [
    "*/TilebreakTests/*",
    "*/Tilebreak/UI/*", "*/Tilebreak/App/*",
    "*/Tilebreak/Game/Scene/*",
    "*/Tilebreak/Themes/*",
    "*/Tilebreak/Game/Services/*",
    "*/DerivedSources/*", "*GeneratedAssetSymbols*",
    # MillerKit is the shared support library (resolved via SwiftPM from
    # GitHub); its sources are not Tilebreak app logic and only appear in
    # the report nondeterministically depending on checkout location.
    "*/MillerKit/*", "*/SourcePackages/*", "*/checkouts/*",
    # Sibling Tether package (TetherKit, with its own tests) is shared cross-play transport, not Tilebreak app logic.
    "*/Tether/swift/*",
    # The vendored MillerSuite package (plans screen, shared by all apps) has its own tests, run by the MillerSuite job.
    "*/Packages/MillerSuite/*",
]
files = {}
for t in d["targets"]:
    if t["name"].endswith("Tests.xctest"):
        continue
    for f in t["files"]:
        p = f["path"]
        if any(fnmatch.fnmatch(p, pat) for pat in EXCLUDE):
            continue
        prev = files.get(p)
        if prev is None or f["coveredLines"] > prev["coveredLines"]:
            files[p] = f
cov = sum(f["coveredLines"] for f in files.values())
ex = sum(f["executableLines"] for f in files.values())
pct = 100.0 * cov / ex if ex else 0.0
print(f"  app-logic coverage: {pct:.2f}% ({cov}/{ex} lines, {len(files)} files)")
print(f"  raw total (no exclusions): {d['lineCoverage']*100:.2f}%")
if pct < min_cov:
    print(f"  FAIL: below MIN_COVERAGE={min_cov:.0f}%")
    worst = sorted(files.values(), key=lambda f: f["lineCoverage"])[:8]
    for f in worst:
        print(f"    {f['lineCoverage']*100:5.1f}%  {f['path'].rsplit('/',1)[-1]}")
    sys.exit(1)
print(f"  OK: >= MIN_COVERAGE={min_cov:.0f}%")
PYEOF

rm -rf "$XCRESULT" "/tmp/tilebreak-coverage-$$.json" "$LOG"
echo "=== coverage gate passed ==="
