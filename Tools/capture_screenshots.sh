#!/usr/bin/env bash
#
# Captures App Store-ready PNGs of Tilebreak from iPhone 17 Pro Max and
# iPad Pro 13-inch simulators, hitting six feature-showcase scenes
# (theme × layout × face set combos). Output goes to screenshots/<device>/
# at the simulator's native resolution, which matches the dimensions
# Apple requires for each device class.
#
# Drop the resulting PNGs into Monkr (https://monkr.wemiller.com/) to
# wrap them in a device frame.
#
# Usage: ./Tools/capture_screenshots.sh
# Requires: xcodegen, Xcode 26+, iPhone + iPad simulators installed.

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"

BUNDLE_ID="com.blainemiller.Tilebreak"
SCHEME="Tilebreak"
APP_NAME="Tilebreak.app"

DEVICES=(
    "iPhone 17 Pro Max:iphone-6.9"
    "iPad Pro 13-inch (M4):ipad-13"
)

OUT_DIR="$PROJECT_ROOT/screenshots"
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

echo "==> Generating Xcode project"
xcodegen generate > /dev/null

SDK_RUNTIME=$(xcrun simctl list runtimes -j | python3 -c "
import json, sys
data = json.load(sys.stdin)
runtimes = [r for r in data['runtimes']
            if r['isAvailable'] and 'iOS' in r['name']]
runtimes.sort(key=lambda r: r['version'], reverse=True)
print(runtimes[0]['identifier']) if runtimes else sys.exit('no iOS runtime')
")

for entry in "${DEVICES[@]}"; do
    DEVICE_NAME="${entry%%:*}"
    OUTPUT_KEY="${entry##*:}"
    DEVICE_OUT="$OUT_DIR/$OUTPUT_KEY"
    mkdir -p "$DEVICE_OUT"

    echo ""
    echo "==> $DEVICE_NAME"

    DEVICE_UDID=$(xcrun simctl list devices "$DEVICE_NAME" -j | python3 -c "
import json, sys
data = json.load(sys.stdin)
for runtime, devices in data['devices'].items():
    for d in devices:
        if d['name'] == '$DEVICE_NAME' and d.get('isAvailable', True):
            print(d['udid']); sys.exit(0)
" || true)

    if [ -z "$DEVICE_UDID" ]; then
        echo "  Creating new $DEVICE_NAME on $SDK_RUNTIME"
        DEVICE_TYPE=$(xcrun simctl list devicetypes -j | python3 -c "
import json, sys
data = json.load(sys.stdin)
for dt in data['devicetypes']:
    if dt['name'] == '$DEVICE_NAME':
        print(dt['identifier']); sys.exit(0)
sys.exit('device type \"$DEVICE_NAME\" not found')
")
        DEVICE_UDID=$(xcrun simctl create "$DEVICE_NAME" "$DEVICE_TYPE" "$SDK_RUNTIME")
    fi

    echo "  UDID: $DEVICE_UDID"

    BOOT_STATE=$(xcrun simctl list devices -j | python3 -c "
import json, sys
data = json.load(sys.stdin)
for devices in data['devices'].values():
    for d in devices:
        if d['udid'] == '$DEVICE_UDID':
            print(d['state']); sys.exit(0)
")
    if [ "$BOOT_STATE" != "Booted" ]; then
        echo "  Booting…"
        xcrun simctl boot "$DEVICE_UDID"
        sleep 5
    fi

    # App Store-clean status bar overrides.
    xcrun simctl status_bar "$DEVICE_UDID" override \
        --time "9:41" \
        --dataNetwork wifi \
        --wifiMode active \
        --wifiBars 3 \
        --cellularMode active \
        --cellularBars 4 \
        --batteryState charged \
        --batteryLevel 100 > /dev/null 2>&1 || true

    echo "  Building…"
    DERIVED="$PROJECT_ROOT/.build-screenshots-$OUTPUT_KEY"
    mkdir -p "$DERIVED"
    if ! xcodebuild \
        -project Tilebreak.xcodeproj \
        -scheme "$SCHEME" \
        -sdk iphonesimulator \
        -destination "platform=iOS Simulator,id=$DEVICE_UDID" \
        -configuration Debug \
        -derivedDataPath "$DERIVED" \
        CODE_SIGNING_ALLOWED=NO \
        build > "$DERIVED/build.log" 2>&1; then
            tail -40 "$DERIVED/build.log"
            exit 1
    fi

    APP_PATH="$DERIVED/Build/Products/Debug-iphonesimulator/$APP_NAME"

    echo "  Installing…"
    xcrun simctl terminate "$DEVICE_UDID" "$BUNDLE_ID" > /dev/null 2>&1 || true
    xcrun simctl uninstall "$DEVICE_UDID" "$BUNDLE_ID" > /dev/null 2>&1 || true
    xcrun simctl install  "$DEVICE_UDID" "$APP_PATH"

    capture_screen() {
        local screen_name="$1"
        local out="$DEVICE_OUT/$screen_name.png"
        echo "  → $screen_name"
        sleep 2.5
        xcrun simctl io "$DEVICE_UDID" screenshot "$out"
    }

    seed() {
        local key="$1"; local value="$2"
        xcrun simctl spawn "$DEVICE_UDID" defaults write "$BUNDLE_ID" "$key" "$value"
    }

    seed_bool() {
        local key="$1"; local value="$2"
        xcrun simctl spawn "$DEVICE_UDID" defaults write "$BUNDLE_ID" "$key" -bool "$value"
    }

    seed_defaults_base() {
        # Tutorial dismissed so deep-link routes go straight to the game.
        seed_bool tilebreak.tutorialSeen true
        # Music off during capture so the engine doesn't take a beat to
        # spin up.
        seed_bool tilebreak.music false
        seed_bool tilebreak.haptics true
        seed_bool tilebreak.sfx true
        seed tilebreak.rules american
    }

    launch_route() {
        local route="$1"
        xcrun simctl terminate "$DEVICE_UDID" "$BUNDLE_ID" > /dev/null 2>&1 || true
        sleep 0.4
        xcrun simctl launch "$DEVICE_UDID" "$BUNDLE_ID" \
            -TilebreakLaunchRoute "$route" > /dev/null
    }

    # 1. Home — Ivory + Classic (brand identity shot)
    seed_defaults_base
    seed tilebreak.theme   ivory
    seed tilebreak.faceSet classic
    seed tilebreak.layout  garden
    launch_route "home"
    capture_screen "01-home-brand"

    # 2. Garden + Ivory + Classic — traditional Mahjong gameplay
    launch_route "game"
    capture_screen "02-garden-ivory-classic"

    # 3. Diamond + Cherry + Garden faces — pink rhombus, variety
    seed tilebreak.theme   cherry
    seed tilebreak.faceSet garden
    seed tilebreak.layout  diamond
    launch_route "game"
    capture_screen "03-diamond-cherry-garden"

    # 4. Turtle + Midnight + Animals — fun + cool aesthetic
    seed tilebreak.theme   midnight
    seed tilebreak.faceSet animals
    seed tilebreak.layout  turtle
    launch_route "game"
    capture_screen "04-turtle-midnight-animals"

    # 5. Cross + Lantern + Symbols — Christian cross, warm theme
    seed tilebreak.theme   lantern
    seed tilebreak.faceSet symbols
    seed tilebreak.layout  cross
    launch_route "game"
    capture_screen "05-cross-lantern-symbols"

    # 6. Pyramid + Cyber + Animals — synthwave bricked pyramid
    seed tilebreak.theme   cyber
    seed tilebreak.faceSet animals
    seed tilebreak.layout  pyramid
    launch_route "game"
    capture_screen "06-pyramid-cyber-animals"

    xcrun simctl status_bar "$DEVICE_UDID" clear > /dev/null 2>&1 || true
    xcrun simctl terminate "$DEVICE_UDID" "$BUNDLE_ID" > /dev/null 2>&1 || true
done

echo ""
echo "==> Done."
echo "    Screenshots in: $OUT_DIR"
echo ""
ls -la "$OUT_DIR"/*/*
echo ""
echo "    Open https://monkr.wemiller.com/, pick iPhone 17 Pro Max"
echo "    frame in orange, and drop in the iphone-6.9/ PNGs. Repeat for"
echo "    iPad Pro 13\" with the ipad-13/ PNGs."
