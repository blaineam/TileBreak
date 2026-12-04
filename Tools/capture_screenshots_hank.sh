#!/usr/bin/env bash
#
# The same captures as capture_screenshots.sh, driven by Hank (see _shared/screenshots/hank-capture.sh):
# the nine scenes, their per-scene seeds, blank-frame check and locales live in Tools/tilebreak.shots.json.
# (TB_ONLY_SCENES retakes stay in the shell script.)
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/../_shared/screenshots/hank-capture.sh"

BUNDLE_ID="com.blainemiller.Tilebreak"
SCHEME="Tilebreak"
PROJECT="Tilebreak.xcodeproj"
DEVICES=(
    "Tilebreak Shots iPhone 17 Pro Max|com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max:iphone-6.9"
    "Tilebreak Shots iPad Pro 13-inch (M5)|com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch-M5-12GB:ipad-13"
)
SCENES_FILE="Tools/tilebreak.shots.json"
DERIVED_PREFIX="/tmp/tilebreak-shots"
XCODEGEN=1
[ -n "${TB_ONLY_DEVICES:-}" ] && export CAP_DEVICES="$TB_ONLY_DEVICES"

# Achievements and high scores are local JSON in the app's Documents folder, so the gallery and score tables
# are shown populated without a Game Center session. Demo data only (the container is freshly installed).
hank_pre_scenes() {
    local docs
    docs="$(xcrun simctl get_app_container "$1" "$BUNDLE_ID" data)/Documents"
    mkdir -p "$docs"
    swift "$PROJECT_ROOT/Tools/seed_screenshot_state.swift" "$docs"
}
hank_capture
