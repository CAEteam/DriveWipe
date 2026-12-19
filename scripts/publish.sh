#!/bin/bash
# Publishes a Drive Wipe release from this Mac. Signing keys never leave it.
#
#   scripts/publish.sh X.Y.Z
#
# Runs the tests, builds a signed + notarized + stapled DMG (scripts/release.sh),
# tags vX.Y.Z, pushes the tag, and creates the GitHub release with:
#   DriveWipe-X.Y.Z.dmg, DriveWipe-X.Y.Z.dmg.sha256, and DriveWipe.dmg (latest).
#
# One-time setup, saves the notarization key in your Keychain:
#   xcrun notarytool store-credentials drivewipe \
#     --key AuthKey_XXXX.p8 --key-id KEYID --issuer ISSUERID
#
# Environment (optional):
#   NOTARY_PROFILE  Keychain profile name (default: drivewipe)
#   TEAM_ID         Team ID; found from your Developer ID certificate if unset

set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

VERSION="${1:-}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "usage: scripts/publish.sh X.Y.Z (for example 1.2.3)"
TAG="v$VERSION"
REPO="CAEteam/DriveWipe"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

export NOTARY_PROFILE="${NOTARY_PROFILE:-drivewipe}"
unset NOTARY_KEY_PATH NOTARY_KEY_ID NOTARY_ISSUER SKIP_NOTARIZE

if [[ -z "${TEAM_ID:-}" ]]; then
    TEAM_ID="$(security find-identity -v -p codesigning \
        | sed -n 's/.*"Developer ID Application: .*(\([A-Z0-9]\{10\}\))".*/\1/p' | sort -u)"
    [[ -n "$TEAM_ID" && "$(wc -l <<<"$TEAM_ID")" -eq 1 ]] \
        || die "couldn't pick one Developer ID certificate; set TEAM_ID (found: ${TEAM_ID:-none})"
fi
export TEAM_ID

echo "==> Checking the repository"
command -v gh >/dev/null || die "install the GitHub CLI: brew install gh"
[[ "$(git branch --show-current)" == "main" ]] || die "switch to main first"
[[ -z "$(git status --porcelain)" ]] || die "commit or stash your changes first"
git fetch -q origin main --tags
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || die "main isn't the same as origin/main; pull or push first"
if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then die "tag $TAG already exists"; fi
xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 \
    || die "no notarization credentials named '$NOTARY_PROFILE' in your Keychain (see the setup note at the top of this script)"

echo "==> Running tests"
if command -v xcodegen >/dev/null; then xcodegen generate --quiet; fi
xcodebuild -project DriveWipe.xcodeproj -scheme DriveWipe -destination 'platform=macOS' \
    -derivedDataPath build/test -quiet test

BUILD_NUMBER="$(git rev-list --count HEAD)"
scripts/release.sh "$VERSION" "$BUILD_NUMBER"

OUT="build/release"
DMG="$OUT/DriveWipe-$VERSION.dmg"
cp "$DMG" "$OUT/DriveWipe.dmg"

echo "==> Tagging $TAG and publishing the release"
git tag -a "$TAG" -m "Drive Wipe $VERSION"
git push -q origin "$TAG"
gh release create "$TAG" -R "$REPO" \
    "$DMG" "$DMG.sha256" "$OUT/DriveWipe.dmg" \
    --title "Drive Wipe $VERSION" --generate-notes --verify-tag

echo "==> Published https://github.com/$REPO/releases/tag/$TAG"
