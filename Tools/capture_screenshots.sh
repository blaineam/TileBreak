#!/usr/bin/env bash
#
# Captures App Store-ready PNGs of Tilebreak from iPhone 17 Pro Max and
# iPad Pro 13-inch simulators. Output goes to screenshots/<device>/ at the
# simulator's native resolution.
#
# The shot list exists to show what the app actually does now. Through 1.3.0
# the store listing was six Classic boards, which depicted none of Arcade,
# the achievement gallery, the score tables, or the end-of-game screen. It
# now leads with Arcade — 24-84 large tiles read at App Store thumbnail size
# in a way a 144-tile Classic board simply does not — and still gives Classic
# the second slot, because it remains the core mode.
#
# Boilerplate (device resolution, boot, status bar, build/install, seeding,
# deep-link launch, screenshot, teardown) lives in the shared capture-lib.sh;
# this script only declares Tilebreak's devices and scenes. The framing +
# App Store Connect upload happen in the shared update-screenshots.sh pipeline.
#
# Every frame is verified against a status-bar leak by cap_screenshot (Vision
# OCR over the top strip): a "back to <OtherApp>" breadcrumb inherited from
# another app on this shared simulator FAILS the run rather than shipping.
#
# Usage: ./Tools/capture_screenshots.sh

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"

# shellcheck disable=SC1091
source "$PROJECT_ROOT/../_shared/screenshots/capture-lib.sh"

BUNDLE_ID="com.blainemiller.Tilebreak"
# iPad prints its own name + full date in the status bar as one OCR blob;
# narrow the band (Kern precedent) and name the app for the leak guard.
export CAP_APP_NAME="Tilebreak"
export CAP_STATUSBAR_STRIP=0.032

SCHEME="Tilebreak"
PROJECT="Tilebreak.xcodeproj"
ROUTE_FLAG="TilebreakLaunchRoute"
END_OVERLAY_FLAG="TilebreakEndOverlayPreview"

# iPadOS prints the foreground app's OWN name in the status bar, so the guard
# has to know our name to tell "us" from a foreign breadcrumb.
export CAP_APP_NAME="Tilebreak"

# "<simulator name>:<output key>:<status-bar strip fraction>"
#
# The strip is the top slice the leak guard OCRs. The default (6%) is sized for
# an iPhone; on the iPad's 2752px-tall canvas 6% is 165px, which reaches past
# the status bar and into the game HUD — the guard then reads "TIME"/"0:04" as
# foreign text and fails a perfectly clean frame. The breadcrumb we actually
# care about is drawn in the leading status-bar slot at y≈31px, so 3.2% (88px)
# still covers it completely while stopping short of the HUD at y≈107px.
DEVICES=(
    "iPhone 17 Pro Max:iphone-6.9:0.06"
    "iPad Pro 13-inch (M5):ipad-13:0.032"
)

OUT_DIR="$PROJECT_ROOT/screenshots"
# NB: only the per-device output dirs are cleared (below), not the whole
# screenshots/ tree — sibling assets like "App Store Screenshots/" must survive.

echo "==> Generating Xcode project"
xcodegen generate > /dev/null

for entry in "${DEVICES[@]}"; do
    IFS=':' read -r DEVICE_NAME OUTPUT_KEY STRIP <<< "$entry"
    export CAP_STATUSBAR_STRIP="$STRIP"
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
        "/tmp/tilebreak-shots-$OUTPUT_KEY"

    seed()      { cap_seed      "$UDID" "$BUNDLE_ID" "$1" "$2"; }
    seed_bool() { cap_seed_bool "$UDID" "$BUNDLE_ID" "$1" "$2"; }
    launch()    { cap_launch    "$UDID" "$BUNDLE_ID" "$1" "$ROUTE_FLAG"; }
    shot()      { cap_screenshot "$UDID" "$SCENE_OUT/$1.png"; }

    # The end-of-game overlay can't be reached by automation (a real clear is
    # 24-72 matches and simctl has no tap primitive), so it's rendered by the
    # app's existing #if DEBUG harness. Passing the harness flag through
    # cap_launch's route-flag slot reuses the breadcrumb-retry logic: the
    # launch becomes `-TilebreakEndOverlayPreview win`, and the harness only
    # tests `arguments.contains(flag)`.
    launch_end_overlay() { cap_launch "$UDID" "$BUNDLE_ID" "win" "$END_OVERLAY_FLAG"; }

    # Achievements and high scores are local JSON in the app's Documents dir,
    # so the gallery and score tables can be shown populated without a Game
    # Center session (which would present system UI and risk a self-referential
    # "◀ Tilebreak" breadcrumb on the following scene). Demo data only — the
    # container is freshly installed, so nothing real is ever in frame.
    echo "  Seeding demo achievements + high scores…"
    DOCS="$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data)/Documents"
    mkdir -p "$DOCS"
    swift "$PROJECT_ROOT/Tools/seed_screenshot_state.swift" "$DOCS"

    seed_defaults_base() {
        # Tutorial dismissed so deep-link routes go straight to the game.
        seed_bool tilebreak.tutorialSeen true
        seed_bool tilebreak.music false
        seed_bool tilebreak.haptics true
        seed_bool tilebreak.sfx true
        seed tilebreak.rules american
    }
    seed_defaults_base

    # Full store scene set, replayable per locale (extra launch args ride
    # via CAP_EXTRA_LAUNCH_ARGS in cap_launch; SCENE_OUT is the output dir).
    capture_scenes() {
    # 1. HERO — Arcade Blossom. The headline mode of 1.3.0, and the shot that
    #    survives thumbnail scaling: 72 big tiles instead of 144 small ones.
    seed tilebreak.mode         arcade
    seed tilebreak.arcadeLayout blossom
    seed tilebreak.theme        cherry
    seed tilebreak.faceSet      garden
    launch "game"; shot "01-arcade-blossom"

    # 2. Classic Garden — still the core mode, and what players search for.
    seed tilebreak.mode    classic
    seed tilebreak.layout  garden
    seed tilebreak.theme   ivory
    seed tilebreak.faceSet classic
    launch "game"; shot "02-classic-garden"

    # 3. Arcade Torii — a second, unmistakably different Arcade silhouette
    #    (a gate: solid lintel over two uprights) at only 30 tiles.
    seed tilebreak.mode         arcade
    seed tilebreak.arcadeLayout torii
    seed tilebreak.theme        midnight
    seed tilebreak.faceSet      animals
    launch "game"; shot "03-arcade-torii"

    # 4. Arcade Crown — a third silhouette, 64 tiles, on the synthwave theme.
    seed tilebreak.arcadeLayout crown
    seed tilebreak.theme        cyber
    seed tilebreak.faceSet      symbols
    launch "game"; shot "04-arcade-crown"

    # 5. End of game — the run's result, when each previous best was set, and
    #    the achievements it just unlocked.
    seed tilebreak.theme jade
    launch_end_overlay; shot "05-endgame"

    # 6. Achievements gallery — 19 of them, unlocked ones stamped gold and
    #    locked ones still showing their goal.
    seed tilebreak.theme lantern
    launch "achievements"; shot "06-achievements"

    # 7. Classic score table — best score, fastest clear and best combo per row.
    seed tilebreak.mode   classic
    seed tilebreak.layout garden
    seed tilebreak.theme  ivory
    launch "scores"; shot "07-scores-classic"

    # 8. Arcade score table — ranked separately, so a 72-tile Arcade clear
    #    never sits above a 144-tile Classic one.
    seed tilebreak.mode         arcade
    seed tilebreak.arcadeLayout blossom
    seed tilebreak.theme        cherry
    launch "scores"; shot "08-scores-arcade"

    # 9. Home — the Classic/Arcade switcher itself, so the mode choice is
    #    legible before install.
    seed tilebreak.theme ivory
    launch "home"; shot "09-home-modes"
    }

    SCENE_OUT="$DEVICE_OUT"
    capture_scenes

    # Localized store sets (CAP_LOCALES=big8): the FULL scene list per listing
    # locale into <rawKey>/<locale>/ on every device leg — these become each
    # locale's App Store screenshots after framing.
    if [ -n "$(cap_locales)" ]; then
        for LOCALE in $(cap_locales); do
            echo "  — locale $LOCALE"
            export CAP_EXTRA_LAUNCH_ARGS="$(cap_locale_args "$LOCALE")"
            SCENE_OUT="$DEVICE_OUT/$LOCALE"
            mkdir -p "$SCENE_OUT"
            capture_scenes
        done
        unset CAP_EXTRA_LAUNCH_ARGS
        SCENE_OUT="$DEVICE_OUT"
    fi

    cap_teardown "$UDID" "$BUNDLE_ID"
done

echo ""
echo "==> Done. Raw screenshots in: $OUT_DIR"
ls -la "$OUT_DIR"/*/*.png 2>/dev/null || true
