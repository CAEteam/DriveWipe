#!/bin/bash
# Builds a Developer ID–signed, notarized and stapled DMG of Drive Wipe.
# Called by scripts/publish.sh; can also be run on its own to build a DMG.
#
# Usage: scripts/release.sh X.Y.Z [build-number]
#
# Environment:
#   TEAM_ID         Apple Developer team ID (required)
#   SIGN_IDENTITY   Signing identity (default: "Developer ID Application")
#   Notarization, one of:
#     NOTARY_PROFILE                              keychain profile from `xcrun notarytool store-credentials`
#     NOTARY_KEY_PATH + NOTARY_KEY_ID + NOTARY_ISSUER   App Store Connect API key
#   SKIP_NOTARIZE=1 builds a signed DMG without notarizing (for testing only)
#
# Output: build/release/DriveWipe-X.Y.Z.dmg and DriveWipe-X.Y.Z.dmg.sha256

set -euo pipefail

VERSION="${1:?usage: scripts/release.sh X.Y.Z [build-number]}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "error: version must look like 1.2.3" >&2; exit 1; }
BUILD_NUMBER="${2:-1}"
: "${TEAM_ID:?error: set TEAM_ID to your Apple Developer team ID}"
SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build/release"
APP_NAME="Drive Wipe"
DMG="$OUT/DriveWipe-$VERSION.dmg"

notary_auth() {
    if [[ -n "${NOTARY_PROFILE:-}" ]]; then
        echo --keychain-profile "$NOTARY_PROFILE"
    else
        : "${NOTARY_KEY_PATH:?set NOTARY_PROFILE or NOTARY_KEY_PATH/NOTARY_KEY_ID/NOTARY_ISSUER}"
        echo --key "$NOTARY_KEY_PATH" --key-id "${NOTARY_KEY_ID:?}" --issuer "${NOTARY_ISSUER:?}"
    fi
}

# Submits a file, waits, and fails with Apple's log if it isn't accepted.
notarize() {
    local file="$1" result status id
    if [[ "${SKIP_NOTARIZE:-0}" == 1 ]]; then
        echo "==> Skipping notarization of $(basename "$file")"
        return
    fi
    echo "==> Notarizing $(basename "$file")"
    # shellcheck disable=SC2046
    result="$(xcrun notarytool submit "$file" $(notary_auth) --wait --output-format json)"
    status="$(plutil -extract status raw - <<<"$result")"
    id="$(plutil -extract id raw - <<<"$result")"
    if [[ "$status" != "Accepted" ]]; then
        echo "error: notarization finished with status: $status" >&2
        # shellcheck disable=SC2046
        xcrun notarytool log "$id" $(notary_auth) >&2 || true
        exit 1
    fi
}

rm -rf "$OUT"
mkdir -p "$OUT"
cd "$ROOT"

if command -v xcodegen >/dev/null; then
    xcodegen generate --quiet
fi

echo "==> Archiving Drive Wipe $VERSION ($BUILD_NUMBER)"
xcodebuild -project DriveWipe.xcodeproj -scheme DriveWipe -configuration Release \
    -destination 'generic/platform=macOS' \
    -archivePath "$OUT/DriveWipe.xcarchive" \
    MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$SIGN_IDENTITY" DEVELOPMENT_TEAM="$TEAM_ID" \
    OTHER_CODE_SIGN_FLAGS="--timestamp" \
    -quiet archive

echo "==> Exporting for Developer ID"
cat >"$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>developer-id</string>
    <key>signingStyle</key><string>manual</string>
    <key>signingCertificate</key><string>$SIGN_IDENTITY</string>
    <key>teamID</key><string>$TEAM_ID</string>
</dict>
</plist>
EOF
xcodebuild -exportArchive -archivePath "$OUT/DriveWipe.xcarchive" \
    -exportPath "$OUT/export" -exportOptionsPlist "$OUT/ExportOptions.plist" -quiet
APP="$OUT/export/$APP_NAME.app"

echo "==> Checking the app signature"
codesign --verify --deep --strict --verbose=2 "$APP"
codesign --display --verbose=2 "$APP" 2>&1 | grep -E "Authority=Developer ID Application|flags=.*runtime" \
    || { echo "error: app is not signed with Developer ID and the hardened runtime" >&2; exit 1; }

ditto -c -k --keepParent "$APP" "$OUT/DriveWipe-app.zip"
notarize "$OUT/DriveWipe-app.zip"
if [[ "${SKIP_NOTARIZE:-0}" != 1 ]]; then
    xcrun stapler staple "$APP"
    spctl --assess --type execute --verbose "$APP"
fi

echo "==> Building the DMG"
STAGING="$OUT/dmg"
mkdir -p "$STAGING"
ditto "$APP" "$STAGING/$APP_NAME.app"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -fs HFS+ -format UDZO -ov "$DMG" -quiet
codesign --sign "$SIGN_IDENTITY" --timestamp "$DMG"

notarize "$DMG"
if [[ "${SKIP_NOTARIZE:-0}" != 1 ]]; then
    xcrun stapler staple "$DMG"
    spctl --assess --type open --context context:primary-signature --verbose "$DMG"
fi

(cd "$OUT" && shasum -a 256 "$(basename "$DMG")" >"$(basename "$DMG").sha256")
echo "==> Done: $DMG"
cat "$DMG.sha256"
