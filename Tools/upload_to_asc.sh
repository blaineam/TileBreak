#!/usr/bin/env bash
#
# Archives Tilebreak, exports an App Store .ipa, and uploads it to
# App Store Connect via xcrun altool using the API key in
# ~/.appstoreconnect/private_keys/.
#
# Requires env vars (set in ~/.zshrc):
#   ASC_API_KEY_ID       e.g. F6GCKDJQ47
#   ASC_API_ISSUER_ID    the UUID from App Store Connect → Users and Access → Keys
#
# Usage: ./Tools/upload_to_asc.sh
# This will:
#   1. Bump the build number (CFBundleVersion) in Info.plist for a unique upload
#   2. Regenerate the Xcode project
#   3. Archive the Release configuration
#   4. Export the .ipa using ExportOptions.plist (app-store-connect distribution)
#   5. Upload via xcrun altool
#
# Tip: ASC requires each upload to have a unique (version, build) pair, so the
# build number bump means you can re-run this script back-to-back without
# editing Info.plist manually.

set -euo pipefail

: "${ASC_API_KEY_ID:?Set ASC_API_KEY_ID in your shell}"
: "${ASC_API_ISSUER_ID:?Set ASC_API_ISSUER_ID in your shell}"

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"

PROJECT_YML="project.yml"
EXPORT_OPTIONS="Tools/ExportOptions.plist"
ARCHIVE_PATH="$PROJECT_ROOT/build/Tilebreak.xcarchive"
EXPORT_PATH="$PROJECT_ROOT/build/ipa"
IPA_NAME="Tilebreak.ipa"

# --- Bump CURRENT_PROJECT_VERSION in project.yml ---
# Info.plist now reads $(CURRENT_PROJECT_VERSION) so the source of
# truth for the build number lives in project.yml.
CURRENT_BUILD=$(awk '/^[[:space:]]*CURRENT_PROJECT_VERSION:/{gsub(/"/, "", $2); print $2; exit}' "$PROJECT_YML")
if [ -z "$CURRENT_BUILD" ]; then
    echo "❌ Could not read CURRENT_PROJECT_VERSION from $PROJECT_YML"
    exit 1
fi
NEW_BUILD=$((CURRENT_BUILD + 1))
echo "==> Bumping build number $CURRENT_BUILD → $NEW_BUILD"
# Use sed in-place; quoted string form preserves yaml quoting.
sed -i.bak -E "s/(CURRENT_PROJECT_VERSION:[[:space:]]*\")[0-9]+(\")/\1${NEW_BUILD}\2/" "$PROJECT_YML"
rm -f "${PROJECT_YML}.bak"

echo "==> Regenerating Xcode project"
xcodegen generate > /dev/null

echo "==> Cleaning build folder"
rm -rf "$PROJECT_ROOT/build"
mkdir -p "$PROJECT_ROOT/build"

echo "==> Archiving (Release)"
xcodebuild \
  -project Tilebreak.xcodeproj \
  -scheme Tilebreak \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM=8ZVSPZYSVF \
  archive 2>&1 | grep -E "(error:|\*\* ARCHIVE)" || true

if [ ! -d "$ARCHIVE_PATH" ]; then
    echo "❌ Archive not produced. Inspect Xcode output above for the failure."
    exit 1
fi

KEY_FILE="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_API_KEY_ID}.p8"
[ -f "$KEY_FILE" ] || { echo "Missing key file: $KEY_FILE"; exit 1; }

echo "==> Exporting .ipa (App Store distribution, ASC API signing)"
xcodebuild \
  -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_PATH" \
  -exportOptionsPlist "$EXPORT_OPTIONS" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY_FILE" \
  -authenticationKeyID "$ASC_API_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_API_ISSUER_ID" \
  2>&1 | grep -E "(error:|\*\* EXPORT)" || true

IPA_PATH="$EXPORT_PATH/$IPA_NAME"
if [ ! -f "$IPA_PATH" ]; then
    echo "❌ .ipa not produced at $IPA_PATH"
    exit 1
fi
echo "    wrote $IPA_PATH ($(du -h "$IPA_PATH" | cut -f1))"

echo "==> Uploading to App Store Connect"
xcrun altool --upload-app \
  --type ios \
  --file "$IPA_PATH" \
  --apiKey "$ASC_API_KEY_ID" \
  --apiIssuer "$ASC_API_ISSUER_ID" 2>&1 | tail -20

echo ""
echo "✅ Upload finished. ASC processes new builds for a few minutes —"
echo "   check https://appstoreconnect.apple.com/apps/6772609707/distribution"
echo "   for the build to appear and become available in TestFlight."
