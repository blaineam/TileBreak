#!/usr/bin/env bash
#
# Creates Tilebreak's Game Center leaderboards in App Store Connect via
# the ASC API. Requires the following env vars (set in ~/.zshrc):
#   ASC_API_KEY_ID       - e.g. ABC123DEFG
#   ASC_API_ISSUER_ID    - the UUID from App Store Connect → Users and Access → Keys
# and the private key at:
#   ~/.appstoreconnect/private_keys/AuthKey_${ASC_API_KEY_ID}.p8
#
# What this script does:
#   1. Generates a short-lived JWT for the API.
#   2. Looks up the Tilebreak app by bundle ID.
#   3. Confirms Game Center is enabled (or prompts the user to enable it
#      in the ASC UI — it can't be flipped on via API).
#   4. Creates three global leaderboards:
#        tilebreak.best_score  (high-to-low, integer)
#        tilebreak.best_time   (low-to-high, elapsed time)
#        tilebreak.best_combo  (high-to-low, integer)
#
# Usage: ./Tools/setup_game_center.sh
# Requires: openssl, jq, curl, python3.

set -euo pipefail

: "${ASC_API_KEY_ID:?Set ASC_API_KEY_ID in your shell}"
: "${ASC_API_ISSUER_ID:?Set ASC_API_ISSUER_ID in your shell}"

KEY_FILE="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_API_KEY_ID}.p8"
[ -f "$KEY_FILE" ] || { echo "Missing key file: $KEY_FILE"; exit 1; }

BUNDLE_ID="com.blainemiller.Tilebreak"
APP_NAME="Tilebreak"

# Mint a JWT (ES256 over ASC API claims).
mint_jwt() {
    local now=$(date +%s)
    local exp=$((now + 1200))  # 20 min, max allowed by Apple
    local header_b64=$(printf '{"alg":"ES256","kid":"%s","typ":"JWT"}' \
        "$ASC_API_KEY_ID" | base64 | tr -d '=' | tr '/+' '_-' | tr -d '\n')
    local payload_b64=$(printf '{"iss":"%s","iat":%d,"exp":%d,"aud":"appstoreconnect-v1"}' \
        "$ASC_API_ISSUER_ID" "$now" "$exp" \
        | base64 | tr -d '=' | tr '/+' '_-' | tr -d '\n')
    local signing_input="${header_b64}.${payload_b64}"
    local sig=$(printf '%s' "$signing_input" \
        | openssl dgst -sha256 -sign "$KEY_FILE" \
        | openssl asn1parse -inform DER \
        | awk -F: '/INTEGER/{printf "%s", $4}' \
        | sed 's/00$//' \
        | xxd -r -p \
        | base64 | tr -d '=' | tr '/+' '_-' | tr -d '\n')
    echo "${signing_input}.${sig}"
}

# Python fallback for JWT signing — openssl's asn1parse approach above is
# fragile across openssl versions. The python path is what we actually use.
mint_jwt_py() {
    python3 - <<PY
import base64, json, time, hashlib, os
from cryptography.hazmat.primitives.serialization import load_pem_private_key
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.hashes import SHA256
from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature

key_id = "$ASC_API_KEY_ID"
issuer = "$ASC_API_ISSUER_ID"
with open("$KEY_FILE", "rb") as f:
    key = load_pem_private_key(f.read(), password=None)

def b64(b): return base64.urlsafe_b64encode(b).rstrip(b"=").decode()

now = int(time.time())
header = b64(json.dumps({"alg":"ES256","kid":key_id,"typ":"JWT"}).encode())
payload = b64(json.dumps({
    "iss":issuer, "iat":now, "exp":now+1200,
    "aud":"appstoreconnect-v1"
}).encode())
signing_input = f"{header}.{payload}".encode()

der_sig = key.sign(signing_input, ec.ECDSA(SHA256()))
r, s = decode_dss_signature(der_sig)
sig = r.to_bytes(32, "big") + s.to_bytes(32, "big")
print(f"{header}.{payload}.{b64(sig)}")
PY
}

if python3 -c "import cryptography" 2>/dev/null; then
    JWT=$(mint_jwt_py)
else
    echo "Installing python cryptography..."
    pip3 install --user --quiet cryptography
    JWT=$(mint_jwt_py)
fi

API="https://api.appstoreconnect.apple.com/v1"
# `-g` disables curl's URL globbing so the `[...]` characters used by
# JSON:API filter/fields syntax don't get expanded as ranges.
auth=(-g -H "Authorization: Bearer $JWT" -H "Content-Type: application/json")

echo "==> Looking up app by bundle ID $BUNDLE_ID"
APP_RESP=$(curl -s "${auth[@]}" \
    "$API/apps?filter[bundleId]=$BUNDLE_ID&fields[apps]=name,bundleId")
APP_ID=$(echo "$APP_RESP" | jq -r '.data[0].id // empty')

if [ -z "$APP_ID" ]; then
    cat <<EOF

❌  No app found in App Store Connect with bundle ID: $BUNDLE_ID

   Apple does not allow apps to be created in App Store Connect via the
   public API — the very first record has to come from an Xcode upload
   or a manual click in App Store Connect.

   Do one of:
     A) Archive Tilebreak in Xcode (Product → Archive) and upload to
        App Store Connect. The app record is auto-created.
     B) Manually create the app at:
          https://appstoreconnect.apple.com/apps   →  ➕  New App
        with Bundle ID = $BUNDLE_ID, Platform = iOS, SKU = tilebreak.

   Then re-run this script and it will pick up where we left off.

EOF
    exit 1
fi

echo "    found app id: $APP_ID"

echo "==> Looking up Game Center detail"
# The presence of a gameCenterDetail record means Game Center is
# enabled on this app. There's no public-API way to flip the toggle
# itself — Apple requires that to happen via App Store Connect UI.
GC_RESP=$(curl -s "${auth[@]}" \
    "$API/apps/$APP_ID/gameCenterDetail" \
    || true)
GC_ID=$(echo "$GC_RESP" | jq -r '.data.id // empty')

if [ -z "$GC_ID" ]; then
    cat <<EOF

⚠️   Game Center isn't enabled on this app yet.

    Open: https://appstoreconnect.apple.com/apps/$APP_ID/distribution
          and turn on "Game Center" under the App Information section.
    Then re-run this script.

EOF
    exit 1
fi

echo "    Game Center detail id: $GC_ID"

# Helper: create a leaderboard if it doesn't already exist.
create_leaderboard() {
    local ref_name="$1"
    local internal_id="$2"
    local sort_order="$3"      # "ASCENDING" (low better) or "DESCENDING" (high better)
    local score_format="$4"    # "INTEGER" or "ELAPSED_TIME_CENTISECOND"

    echo "==> Ensuring leaderboard $internal_id ($ref_name)"

    # List current leaderboards on the gameCenterDetail. The relationship
    # name is gameCenterLeaderboards (plural) on the detail resource.
    LIST=$(curl -s "${auth[@]}" \
        "$API/gameCenterDetails/$GC_ID/gameCenterLeaderboards?limit=200")
    EXISTING=$(echo "$LIST" \
        | jq -r --arg vid "$internal_id" '.data[] | select(.attributes.vendorIdentifier==$vid) | .id' \
        | head -1)
    if [ -n "$EXISTING" ]; then
        echo "    already exists ($EXISTING)"
        return
    fi

    cat > /tmp/lb_create.json <<JSON
{
  "data": {
    "type": "gameCenterLeaderboards",
    "attributes": {
      "referenceName": "$ref_name",
      "vendorIdentifier": "$internal_id",
      "defaultFormatter": "$score_format",
      "submissionType": "BEST_SCORE",
      "scoreSortType": "$sort_order"
    },
    "relationships": {
      "gameCenterDetail": {
        "data": { "type": "gameCenterDetails", "id": "$GC_ID" }
      }
    }
  }
}
JSON
    RESP=$(curl -s -X POST "${auth[@]}" \
        --data @/tmp/lb_create.json \
        "$API/gameCenterLeaderboards")
    NEW_ID=$(echo "$RESP" | jq -r '.data.id // empty')
    if [ -z "$NEW_ID" ]; then
        echo "    creation failed:"
        echo "$RESP" | jq '.errors // .'
        return 1
    fi
    echo "    created ($NEW_ID)"

    # Add the default localization so the leaderboard shows a name in
    # Game Center (otherwise it appears blank).
    cat > /tmp/lb_loc.json <<JSON
{
  "data": {
    "type": "gameCenterLeaderboardLocalizations",
    "attributes": {
      "locale": "en-US",
      "name": "$ref_name",
      "formatterOverride": "$score_format"
    },
    "relationships": {
      "gameCenterLeaderboard": {
        "data": { "type": "gameCenterLeaderboards", "id": "$NEW_ID" }
      }
    }
  }
}
JSON
    LOC_RESP=$(curl -s -X POST "${auth[@]}" \
        --data @/tmp/lb_loc.json \
        "$API/gameCenterLeaderboardLocalizations")
    if echo "$LOC_RESP" | jq -e '.errors' > /dev/null 2>&1; then
        echo "    localization failed:"
        echo "$LOC_RESP" | jq '.errors'
    fi
}

create_leaderboard "Best Score"   "tilebreak.best_score" "DESC" "INTEGER"
create_leaderboard "Fastest Time" "tilebreak.best_time"  "ASC"  "ELAPSED_TIME_CENTISECOND"
create_leaderboard "Best Combo"   "tilebreak.best_combo" "DESC" "INTEGER"

echo ""
echo "✅ Done. Leaderboards live at:"
echo "   https://appstoreconnect.apple.com/apps/$APP_ID/distribution/gameCenter"
echo ""
echo "   Note: leaderboards remain in 'Not Live' state until you submit"
echo "   them with your next app version. The IDs are already correct"
echo "   for the game to submit scores against."
