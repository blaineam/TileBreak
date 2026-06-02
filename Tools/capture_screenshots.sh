#!/usr/bin/env bash
#
# Captures App Store-ready PNGs of Tilebreak from iPhone 17 Pro Max and
# iPad Pro 13-inch simulators, hitting six feature-showcase scenes
# (theme × layout × face set combos). Output goes to screenshots/<device>/
# at the simulator's native resolution.
#
# Boilerplate (device resolution, boot, status bar, build/install, seeding,
# deep-link launch, screenshot, teardown) lives in the shared capture-lib.sh;
# this script only declares Tilebreak's devices and scenes. The framing +
# App Store Connect upload happen in the shared update-screenshots.sh pipeline.
#
# Usage: ./Tools/capture_screenshots.sh

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"

# shellcheck disable=SC1091
source "$PROJECT_ROOT/../_shared/screenshots/capture-lib.sh"

BUNDLE_ID="com.blainemiller.Tilebreak"
SCHEME="Tilebreak"
PROJECT="Tilebreak.xcodeproj"
ROUTE_FLAG="TilebreakLaunchRoute"

DEVICES=(
    "iPhone 17 Pro Max:iphone-6.9"
    "iPad Pro 13-inch (M4):ipad-13"
)

OUT_DIR="$PROJECT_ROOT/screenshots"
# NB: only the per-device output dirs are cleared (below), not the whole
# screenshots/ tree — sibling assets like "App Store Screenshots/" must survive.

echo "==> Generating Xcode project"
xcodegen generate > /dev/null

for entry in "${DEVICES[@]}"; do
    DEVICE_NAME="${entry%%:*}"
    OUTPUT_KEY="${entry##*:}"
    DEVICE_OUT="$OUT_DIR/$OUTPUT_KEY"
    rm -rf "$DEVICE_OUT"   # clear only this device's captures, not siblings

    echo ""
    echo "==> $DEVICE_NAME"
    UDID="$(cap_resolve_udid "$DEVICE_NAME")"
    echo "  UDID: $UDID"
    cap_boot "$UDID"
    cap_clean_statusbar "$UDID"

    echo "  Building…"
    cap_build_install "$UDID" "$PROJECT" "$SCHEME" "$BUNDLE_ID" \
        "$PROJECT_ROOT/.build-screenshots-$OUTPUT_KEY"

    seed()      { cap_seed      "$UDID" "$BUNDLE_ID" "$1" "$2"; }
    seed_bool() { cap_seed_bool "$UDID" "$BUNDLE_ID" "$1" "$2"; }
    launch()    { cap_launch    "$UDID" "$BUNDLE_ID" "$1" "$ROUTE_FLAG"; }
    shot()      { cap_screenshot "$UDID" "$DEVICE_OUT/$1.png"; }

    seed_defaults_base() {
        # Tutorial dismissed so deep-link routes go straight to the game.
        seed_bool tilebreak.tutorialSeen true
        seed_bool tilebreak.music false
        seed_bool tilebreak.haptics true
        seed_bool tilebreak.sfx true
        seed tilebreak.rules american
    }

    # 1. Home — Ivory + Classic (brand identity shot)
    seed_defaults_base
    seed tilebreak.theme   ivory
    seed tilebreak.faceSet classic
    seed tilebreak.layout  garden
    launch "home"; shot "01-home-brand"

    # 2. Garden + Ivory + Classic — traditional Mahjong gameplay
    launch "game"; shot "02-garden-ivory-classic"

    # 3. Diamond + Cherry + Garden faces — pink rhombus, variety
    seed tilebreak.theme   cherry
    seed tilebreak.faceSet garden
    seed tilebreak.layout  diamond
    launch "game"; shot "03-diamond-cherry-garden"

    # 4. Turtle + Midnight + Animals — fun + cool aesthetic
    seed tilebreak.theme   midnight
    seed tilebreak.faceSet animals
    seed tilebreak.layout  turtle
    launch "game"; shot "04-turtle-midnight-animals"

    # 5. Cross + Lantern + Symbols — Christian cross, warm theme
    seed tilebreak.theme   lantern
    seed tilebreak.faceSet symbols
    seed tilebreak.layout  cross
    launch "game"; shot "05-cross-lantern-symbols"

    # 6. Pyramid + Cyber + Animals — synthwave bricked pyramid
    seed tilebreak.theme   cyber
    seed tilebreak.faceSet animals
    seed tilebreak.layout  pyramid
    launch "game"; shot "06-pyramid-cyber-animals"

    cap_teardown "$UDID" "$BUNDLE_ID"
done

echo ""
echo "==> Done. Raw screenshots in: $OUT_DIR"
ls -la "$OUT_DIR"/*/* 2>/dev/null || true
