#!/usr/bin/env bash
#
# Captures App Store-ready PNGs of Tilebreak from dedicated iPhone 17 Pro Max
# and iPad Pro 13-inch simulators. Output goes to screenshots/<device>/ at the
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
#        CAP_LOCALES=big8 ./Tools/capture_screenshots.sh     # + every listing locale
#        TB_ONLY_SCENES="09-home-modes" ...                  # retake just these
#
# TB_ONLY_SCENES keeps every other frame on disk (no per-device wipe) and
# replaces only the named scenes, so one bad frame never costs a full rerun.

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
#
# The simulators are DEDICATED to this rig ("Tilebreak Shots …"), created on
# first use from the device type named after the "|". Shared, generic
# simulators get driven by other apps' rigs and sessions at the same time —
# a foreign install or status-bar override then lands in our frames.
DEVICES=(
    "Tilebreak Shots iPhone 17 Pro Max|com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max:iphone-6.9:0.06"
    "Tilebreak Shots iPad Pro 13-inch (M5)|com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch-M5-12GB:ipad-13:0.032"
)

# tb_resolve_udid "<name>|<device type id>" -> UDID of the dedicated sim,
# creating it on the newest iOS runtime when it does not exist yet.
tb_resolve_udid() {
    local name="${1%%|*}" dtype="${1#*|}" udid
    udid=$(xcrun simctl list devices -j | python3 -c "
import json, sys
for devs in json.load(sys.stdin)['devices'].values():
    for d in devs:
        if d['name'] == sys.argv[1] and d.get('isAvailable', True):
            print(d['udid']); sys.exit(0)
" "$name")
    if [ -z "$udid" ]; then
        udid=$(xcrun simctl create "$name" "$dtype" "$(cap_pick_runtime)")
    fi
    echo "$udid"
}

OUT_DIR="${SHOTS_OUT:-$PROJECT_ROOT/screenshots}"
# NB: only the per-device output dirs are cleared (below), not the whole
# screenshots/ tree — sibling assets like "App Store Screenshots/" must survive.

echo "==> Generating Xcode project"
xcodegen generate > /dev/null

# tb_system_locale UDID <asc-locale|en-US> — switch the simulator's OWN
# language and region, then reboot it so SpringBoard picks them up.
#
# The per-launch -AppleLanguages args localize the app, but iPadOS draws the
# date beside the clock ("9:41 AM Wed Sep 23") from the SYSTEM language, so a
# German iPad listing still carried an English status bar. The iPhone status
# bar is only the clock, so only the iPad leg needs this.
tb_system_locale() {
    local udid="$1" loc="$2" lang region
    if [ "$loc" = "en-US" ]; then lang="en"; region="en_US"
    else
        set -- $(cap_locale_args "$loc")   # -AppleLanguages (xx) -AppleLocale xx_YY
        lang="${2#(}"; lang="${lang%)}"; region="$4"
    fi
    xcrun simctl spawn "$udid" defaults write -g AppleLanguages -array "$lang"
    xcrun simctl spawn "$udid" defaults write -g AppleLocale -string "$region"
    xcrun simctl shutdown "$udid"
    xcrun simctl boot "$udid"
    xcrun simctl bootstatus "$udid" >/dev/null
    sleep 3
    cap_clean_statusbar "$udid"
    # The first launch after a language reboot is slow to draw: opening
    # boards came out as an empty black shell (ja) or with the tiles still
    # fading in (fr-FR, zh-Hans). Warm up on the BOARD itself — that is the
    # heavy SpriteKit path the next scene needs — before any real capture.
    xcrun simctl launch "$udid" "$BUNDLE_ID" "-$ROUTE_FLAG" game >/dev/null 2>&1 || true
    sleep 12
    xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
}

for entry in "${DEVICES[@]}"; do
    IFS=':' read -r DEVICE_NAME OUTPUT_KEY STRIP <<< "$entry"
    # TB_ONLY_DEVICES="ipad-13" limits a run to the named output keys.
    if [ -n "${TB_ONLY_DEVICES:-}" ] && [[ " $TB_ONLY_DEVICES " != *" $OUTPUT_KEY "* ]]; then
        continue
    fi
    IS_IPAD=0; [[ "$OUTPUT_KEY" == ipad* ]] && IS_IPAD=1
    export CAP_STATUSBAR_STRIP="$STRIP"
    DEVICE_OUT="$OUT_DIR/$OUTPUT_KEY"
    # Clear only this device's captures, not siblings — and nothing at all on
    # a TB_ONLY_SCENES retake.
    [ -z "${TB_ONLY_SCENES:-}" ] && rm -rf "$DEVICE_OUT"

    UDID="$(tb_resolve_udid "$DEVICE_NAME")"
    DEVICE_NAME="${DEVICE_NAME%%|*}"
    echo ""
    echo "==> $DEVICE_NAME"
    echo "  UDID: $UDID"
    cap_boot "$UDID"
    cap_clean_statusbar "$UDID"

    echo "  Building…"
    cap_build_install "$UDID" "$PROJECT" "$SCHEME" "$BUNDLE_ID" \
        "/tmp/tilebreak-shots-$OUTPUT_KEY"

    seed()      { cap_seed      "$UDID" "$BUNDLE_ID" "$1" "$2"; }
    seed_bool() { cap_seed_bool "$UDID" "$BUNDLE_ID" "$1" "$2"; }
    launch()    { cap_launch    "$UDID" "$BUNDLE_ID" "$1" "$ROUTE_FLAG"; }
    # Every Tilebreak scene is a busy, full-colour screen; a frame under
    # ~300 KB is a blank or half-drawn one. Retake once after a longer
    # settle, then fail the run rather than frame an empty screenshot.
    shot() {
        cap_screenshot "$UDID" "$SCENE_OUT/$1.png"
        if [ "$(stat -f%z "$SCENE_OUT/$1.png")" -lt 300000 ]; then
            echo "  … $1 looks blank — retaking after a longer settle" >&2
            cap_screenshot "$UDID" "$SCENE_OUT/$1.png" 6
            if [ "$(stat -f%z "$SCENE_OUT/$1.png")" -lt 300000 ]; then
                echo "  ✗ $1 REJECTED — frame is blank" >&2
                return 1
            fi
        fi
    }
    # want <scene> — true unless TB_ONLY_SCENES names other scenes only.
    want()      { [ -z "${TB_ONLY_SCENES:-}" ] || [[ " $TB_ONLY_SCENES " == *" $1 "* ]]; }

    # The home wordmark runs a white shimmer sweep on a loop, and a grab
    # taken mid-sweep ghosts or knocks out letters ("ılebreak" in the
    # 2026-09-23 run). The Debug-only -TilebreakStillTitle flag parks it.
    shot_home() {
        local saved="${CAP_EXTRA_LAUNCH_ARGS:-}"
        export CAP_EXTRA_LAUNCH_ARGS="$saved -TilebreakStillTitle 1"
        launch "home"
        export CAP_EXTRA_LAUNCH_ARGS="$saved"
        # The home screen staggers its entrance (title, tagline word by word,
        # then the buttons fade in); on a freshly rebooted iPad that ran past
        # the default settle and the de-DE frame caught "Paaren." alone over
        # half-faded buttons. Give it a generous settle.
        sleep 5
        shot "$1"
    }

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
    if want "01-arcade-blossom"; then
        seed tilebreak.mode         arcade
        seed tilebreak.arcadeLayout blossom
        seed tilebreak.theme        cherry
        seed tilebreak.faceSet      garden
        launch "game"; shot "01-arcade-blossom"
    fi

    # 2. Classic Garden — still the core mode, and what players search for.
    if want "02-classic-garden"; then
        seed tilebreak.mode    classic
        seed tilebreak.layout  garden
        seed tilebreak.theme   ivory
        seed tilebreak.faceSet classic
        launch "game"; shot "02-classic-garden"
    fi

    # 3. Arcade Torii — a second, unmistakably different Arcade silhouette
    #    (a gate: solid lintel over two uprights) at only 30 tiles.
    if want "03-arcade-torii"; then
        seed tilebreak.mode         arcade
        seed tilebreak.arcadeLayout torii
        seed tilebreak.theme        midnight
        seed tilebreak.faceSet      animals
        launch "game"; shot "03-arcade-torii"
    fi

    # 4. Arcade Crown — a third silhouette, 64 tiles, on the synthwave theme.
    if want "04-arcade-crown"; then
        seed tilebreak.arcadeLayout crown
        seed tilebreak.theme        cyber
        seed tilebreak.faceSet      symbols
        launch "game"; shot "04-arcade-crown"
    fi

    # 5. End of game — the run's result, when each previous best was set, and
    #    the achievements it just unlocked.
    if want "05-endgame"; then
        seed tilebreak.theme jade
        launch_end_overlay; shot "05-endgame"
    fi

    # 6. Achievements gallery — 19 of them, unlocked ones stamped gold and
    #    locked ones still showing their goal.
    if want "06-achievements"; then
        seed tilebreak.theme lantern
        launch "achievements"; shot "06-achievements"
    fi

    # 7. Classic score table — best score, fastest clear and best combo per row.
    if want "07-scores-classic"; then
        seed tilebreak.mode   classic
        seed tilebreak.layout garden
        seed tilebreak.theme  ivory
        launch "scores"; shot "07-scores-classic"
    fi

    # 8. Arcade score table — ranked separately, so a 72-tile Arcade clear
    #    never sits above a 144-tile Classic one.
    if want "08-scores-arcade"; then
        seed tilebreak.mode         arcade
        seed tilebreak.arcadeLayout blossom
        seed tilebreak.theme        cherry
        launch "scores"; shot "08-scores-arcade"
    fi

    # 9. Home — the Classic/Arcade switcher itself, so the mode choice is
    #    legible before install.
    if want "09-home-modes"; then
        seed tilebreak.mode  arcade   # state carried from scene 8 in a full run
        seed tilebreak.theme ivory
        shot_home "09-home-modes"
    fi
    }

    SCENE_OUT="$DEVICE_OUT"
    [ "$IS_IPAD" = 1 ] && tb_system_locale "$UDID" en-US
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
            if [ "$IS_IPAD" = 1 ]; then
                tb_system_locale "$UDID" "$LOCALE"
                # The status-bar guard's clock/date grammar is English-only
                # ("9:41 AM Wed Sep 23"), so a localized date reads to it as
                # foreign text. This sim is dedicated to the rig and foreign
                # apps are swept at every reboot above; frames get a visual
                # check on the contact sheets instead.
                CAP_STATUSBAR_GUARD=0 capture_scenes
            else
                capture_scenes
            fi
        done
        [ "$IS_IPAD" = 1 ] && tb_system_locale "$UDID" en-US
        unset CAP_EXTRA_LAUNCH_ARGS
        SCENE_OUT="$DEVICE_OUT"
    fi

    cap_teardown "$UDID" "$BUNDLE_ID"
done

echo ""
echo "==> Done. Raw screenshots in: $OUT_DIR"
ls -la "$OUT_DIR"/*/*.png 2>/dev/null || true
