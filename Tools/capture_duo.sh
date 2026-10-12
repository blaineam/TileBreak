#!/usr/bin/env bash
#
# Captures Tilebreak on the iPhone Duo: the COVER panel (1398x2034) and the INNER panel
# (2853x2007 landscape when unfolded) — App Store slot APP_IPHONE_DUO.
#
# Same scenes, seeding, demo data and launch arguments as Tools/capture_screenshots.sh (the
# iPhone leg), but each scene is shot ONLY on the panel DUO_PLAN (.local-screenshots.conf)
# assigns it, so every screen appears once — opened (inner) or folded (cover).
#
# PRECONDITION: two booted iPhone Duo simulators, one folded (cover live) and one unfolded
# (inner live). A fresh boot always comes up folded and the fold cannot be scripted, so
# unfold one in Xcode's device hub once; this script never boots, reboots or shuts a Duo sim
# down (that would drop the posture). See _shared/screenshots/capture-lib.sh (cap_duo_*).
#
# Output: screenshots/iphone-duo-cover/ and screenshots/iphone-duo-inner/ (+ <locale>/ with
# CAP_LOCALES, via launch arguments only).
#
# Usage: ./Tools/capture_duo.sh
#        CAP_LOCALES=big8 ./Tools/capture_duo.sh
#        TB_ONLY_SCENES="09-home-modes" ./Tools/capture_duo.sh   # retake just these
#        CAP_SKIP_CLEAN=1 ./Tools/capture_duo.sh                 # keep existing output dirs
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/../_shared/screenshots/capture-lib.sh"

BUNDLE_ID="com.blainemiller.Tilebreak"
export CAP_APP_NAME="Tilebreak"
export CAP_STATUSBAR_STRIP=0.032
OUT_DIR="$PROJECT_ROOT/screenshots"
ROUTE_FLAG="TilebreakLaunchRoute"
END_OVERLAY_FLAG="TilebreakEndOverlayPreview"

xcodegen generate > /dev/null 2>&1 || true
cap_duo_prepare "Tilebreak.xcodeproj" "Tilebreak" "$BUNDLE_ID" \
    "$HOME/Library/Developer/Xcode/DerivedData/tilebreak-shots-duo"

# shellcheck disable=SC1091
source "$PROJECT_ROOT/.local-screenshots.conf"
plan_posture() { local e; for e in "${DUO_PLAN[@]}"; do [ "${e%%:*}" = "$1" ] && { echo "${e##*:}"; return; }; done; }

# Demo achievements + high scores are local JSON in each install's Documents dir; seed both sims.
for POSTURE in cover inner; do
    U="$(cap_duo_udid "$POSTURE")"
    echo "  Seeding demo achievements + high scores ($POSTURE)…"
    DOCS="$(xcrun simctl get_app_container "$U" "$BUNDLE_ID" data)/Documents"
    mkdir -p "$DOCS"
    swift "$PROJECT_ROOT/Tools/seed_screenshot_state.swift" "$DOCS"
    # Tutorial dismissed so deep-link routes go straight to the game.
    cap_seed_bool "$U" "$BUNDLE_ID" tilebreak.tutorialSeen true
    cap_seed_bool "$U" "$BUNDLE_ID" tilebreak.music false
    cap_seed_bool "$U" "$BUNDLE_ID" tilebreak.haptics true
    cap_seed_bool "$U" "$BUNDLE_ID" tilebreak.sfx true
    cap_seed      "$U" "$BUNDLE_ID" tilebreak.rules american
done

# Match capture_screenshots.sh: clear only the planned dirs, never other locales' when told to skip.
if [ -z "${CAP_SKIP_CLEAN:-}" ] && [ -z "${TB_ONLY_SCENES:-}" ]; then
    for POSTURE in cover inner; do rm -rf "$OUT_DIR/iphone-duo-$POSTURE"; done
fi
for POSTURE in cover inner; do mkdir -p "$OUT_DIR/iphone-duo-$POSTURE"; done

want() { [ -z "${TB_ONLY_SCENES:-}" ] || [[ " $TB_ONLY_SCENES " == *" $1 "* ]]; }

# Per-scene state: "<file>|<route>|<routeFlag>|<seed k=v ...>|<extra launch args>".
# Seeds are explicit per scene (the iPhone rig carries state scene to scene; the Duo rig
# splits scenes across two sims, so nothing may depend on the previous scene).
SCENES=(
    "01-arcade-blossom|game|$ROUTE_FLAG|mode=arcade arcadeLayout=blossom theme=cherry faceSet=garden|"
    "02-classic-garden|game|$ROUTE_FLAG|mode=classic layout=garden theme=ivory faceSet=classic|"
    "03-arcade-torii|game|$ROUTE_FLAG|mode=arcade arcadeLayout=torii theme=midnight faceSet=animals|"
    "04-arcade-crown|game|$ROUTE_FLAG|mode=arcade arcadeLayout=crown theme=cyber faceSet=symbols|"
    "05-endgame|win|$END_OVERLAY_FLAG|mode=arcade arcadeLayout=crown theme=jade|"
    "06-achievements|achievements|$ROUTE_FLAG|mode=arcade arcadeLayout=crown theme=lantern|"
    "07-scores-classic|scores|$ROUTE_FLAG|mode=classic layout=garden theme=ivory|"
    "08-scores-arcade|scores|$ROUTE_FLAG|mode=arcade arcadeLayout=blossom theme=cherry|"
    "09-home-modes|home|$ROUTE_FLAG|mode=arcade arcadeLayout=blossom theme=ivory|-TilebreakStillTitle 1"
)

capture_locale() {  # capture_locale <locale or "" for the English base>
    local locale="$1" entry file route flag seeds extra nn posture udid dir kv settle out
    local args=""; [ -n "$locale" ] && args="$(cap_locale_args "$locale")"
    echo "  — ${locale:-en-US}"
    for entry in "${SCENES[@]}"; do
        IFS='|' read -r file route flag seeds extra <<<"$entry"
        want "$file" || continue
        nn="${file%%-*}"; posture="$(plan_posture "$nn")"
        [ -n "$posture" ] || { echo "  ✗ $file is not in DUO_PLAN" >&2; return 1; }
        udid="$(cap_duo_udid "$posture")"
        dir="$OUT_DIR/iphone-duo-$posture"; [ -n "$locale" ] && dir="$dir/$locale"; mkdir -p "$dir"
        for kv in $seeds; do cap_seed "$udid" "$BUNDLE_ID" "tilebreak.${kv%%=*}" "${kv#*=}"; done
        cap_terminate_foreign "$udid" "$BUNDLE_ID"
        CAP_EXTRA_LAUNCH_ARGS="$args $extra" cap_launch "$udid" "$BUNDLE_ID" "$route" "$flag"
        # The home screen staggers its entrance; the board is a heavy SpriteKit path.
        settle=4; [ "$route" = home ] && settle=8
        out="$dir/$file.png"
        cap_duo_shot "$posture" "$out" "$settle"
        # Every Tilebreak scene is a busy full-colour screen; <300 KB is blank/half-drawn.
        if [ "$(stat -f%z "$out")" -lt 300000 ]; then
            echo "  … $file looks blank — retaking after a longer settle" >&2
            cap_duo_shot "$posture" "$out" 8
            [ "$(stat -f%z "$out")" -ge 300000 ] || { echo "  ✗ $file REJECTED — frame is blank" >&2; return 1; }
        fi
    done
}

capture_locale ""
for LOCALE in $(cap_locales); do capture_locale "$LOCALE"; done
for POSTURE in cover inner; do xcrun simctl terminate "$(cap_duo_udid "$POSTURE")" "$BUNDLE_ID" >/dev/null 2>&1 || true; done
echo "✓ Duo captures: $OUT_DIR/iphone-duo-{cover,inner}"
