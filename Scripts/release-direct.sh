#!/bin/bash
# Build, sign, notarize and update the signed Direct release appcast on this Mac.
# Uses Xcode automatic signing and Xcode Accounts for notarization, and the
# Sparkle private key stored in the login keychain.
set -euo pipefail

PAGES_DIR=""
OUTPUT_DIR=""
NOTES_PATH=""
TAG=""
SPARKLE_TOOLS=""
HIGH_WATER_FILE=""
WITHDRAWN_BUILDS=""
DRY_RUN=0

usage() {
    cat <<'USAGE'
usage: Scripts/release-direct.sh [options]

Builds, signs, and notarizes Put Direct, then generates and installs the signed
Sparkle appcast into the gh-pages checkout.

Requires:
  - a clean checkout and Xcode 27 with the macOS 27 SDK
  - Xcode Accounts signing and notarization configured on this Mac
  - the Sparkle Ed25519 key in the login keychain (account SPARKLE_ED_ACCOUNT,
    default "ed25519")
  - reviewed release notes at release-notes/<version>.md (or --notes)

Options:
  --pages-dir <dir>        gh-pages checkout containing appcast.xml
                           (default: ../PutPages)
  --output-dir <dir>       release artifact directory
                           (default: build/direct-release)
  --notes <path>           release notes Markdown
                           (default: release-notes/<version>.md)
  --tag <tag>              release tag (default: v<version>)
  --sparkle-tools <dir>    pinned Sparkle bin directory
  --high-water-file <path> optional release history JSON
  --withdrawn-builds <csv> optional comma-separated withdrawn builds
  --dry-run                run package-direct-release.sh --dry-run and stop
  -h, --help               show this help
USAGE
}

while [ $# -gt 0 ]; do
    case "$1" in
        --pages-dir) PAGES_DIR="${2:-}"; shift 2 ;;
        --output-dir) OUTPUT_DIR="${2:-}"; shift 2 ;;
        --notes) NOTES_PATH="${2:-}"; shift 2 ;;
        --tag) TAG="${2:-}"; shift 2 ;;
        --sparkle-tools) SPARKLE_TOOLS="${2:-}"; shift 2 ;;
        --high-water-file) HIGH_WATER_FILE="${2:-}"; shift 2 ;;
        --withdrawn-builds) WITHDRAWN_BUILDS="${2:-}"; shift 2 ;;
        --dry-run) DRY_RUN=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "error: unknown argument: $1" >&2; exit 2 ;;
    esac
done

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

fail() { echo "error: $*" >&2; exit 1; }
note() { echo "==> $*"; }

if [ -z "$PAGES_DIR" ]; then
    PAGES_DIR="$ROOT/../PutPages"
fi
if [ "$DRY_RUN" -eq 0 ]; then
    [ -d "$PAGES_DIR" ] || fail "gh-pages checkout not found at $PAGES_DIR (create ../PutPages or pass --pages-dir)"
    PAGES_DIR="$(cd "$PAGES_DIR" && pwd)"
fi

config_value() {
    awk -F ' = ' -v key="$1" '$1 == key { print $2; exit }' Config/Put.xcconfig
}
VERSION="$(config_value MARKETING_VERSION)"
BUILD="$(config_value CURRENT_PROJECT_VERSION)"
[ -n "$VERSION" ] || fail "missing MARKETING_VERSION in Config/Put.xcconfig"
[ -n "$BUILD" ] || fail "missing CURRENT_PROJECT_VERSION in Config/Put.xcconfig"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "MARKETING_VERSION must be MAJOR.MINOR.PATCH (found $VERSION)"
[[ "$BUILD" =~ ^[1-9][0-9]*$ ]] || fail "CURRENT_PROJECT_VERSION must be a positive integer (found $BUILD)"

if [ -z "$TAG" ]; then
    TAG="v$VERSION"
fi
[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "tag must be vMAJOR.MINOR.PATCH (found $TAG)"
[ "$TAG" = "v$VERSION" ] || fail "tag $TAG does not match version $VERSION"
if [ -z "$NOTES_PATH" ]; then
    NOTES_PATH="$ROOT/release-notes/$VERSION.md"
fi
if [ "$DRY_RUN" -eq 0 ]; then
    [ -f "$NOTES_PATH" ] || fail "missing release notes: $NOTES_PATH"
    NOTES_DIR="$(cd "$(dirname "$NOTES_PATH")" && pwd)"
    NOTES_PATH="$NOTES_DIR/$(basename "$NOTES_PATH")"
fi
if [ -z "$OUTPUT_DIR" ]; then
    OUTPUT_DIR="$ROOT/build/direct-release"
fi
PACKAGE_ARGS=(--output-dir "$OUTPUT_DIR")
if [ "$DRY_RUN" -eq 1 ]; then
    PACKAGE_ARGS+=(--dry-run)
fi
"$ROOT/Scripts/package-direct-release.sh" "${PACKAGE_ARGS[@]}"
if [ "$DRY_RUN" -eq 1 ]; then
    exit 0
fi

mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"
ARTIFACT="Put-${VERSION}-${BUILD}.zip"
ZIP_PATH="$OUTPUT_DIR/$ARTIFACT"
METADATA_PATH="$ZIP_PATH.metadata"
[ -f "$ZIP_PATH" ] || fail "packaging did not produce $ZIP_PATH"
[ -f "$METADATA_PATH" ] || fail "packaging did not produce $METADATA_PATH"
[ "$(awk -F= '$1=="version" {print $2}' "$METADATA_PATH")" = "$VERSION" ] || fail "packaged version does not match Config/Put.xcconfig"
[ "$(awk -F= '$1=="build" {print $2}' "$METADATA_PATH")" = "$BUILD" ] || fail "packaged build does not match Config/Put.xcconfig"

if [ -z "$SPARKLE_TOOLS" ] && [ -z "${SPARKLE_TOOLS_DIR:-}" ]; then
    note "Resolving pinned Sparkle tools"
    xcodebuild -project "$ROOT/Put.xcodeproj" -scheme Put -resolvePackageDependencies >/dev/null
fi

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/put-appcast-release.XXXXXX")"
INSTALL_TMP=""
cleanup() {
    if [ -n "$INSTALL_TMP" ]; then
        rm -f "$INSTALL_TMP"
    fi
    rm -rf "$WORK_DIR"
}
trap cleanup EXIT

CANDIDATE="$WORK_DIR/appcast.xml"
EXISTING_FEED="$PAGES_DIR/appcast.xml"
APPCAST_ARGS=(
    --tag "$TAG"
    --version "$VERSION"
    --build "$BUILD"
    --zip "$ZIP_PATH"
    --notes "$NOTES_PATH"
    --output "$CANDIDATE"
)
if [ -f "$EXISTING_FEED" ]; then
    APPCAST_ARGS+=(--existing-feed "$EXISTING_FEED")
fi
if [ -n "$SPARKLE_TOOLS" ]; then
    APPCAST_ARGS+=(--sparkle-tools "$SPARKLE_TOOLS")
fi
if [ -n "$HIGH_WATER_FILE" ]; then
    APPCAST_ARGS+=(--high-water-file "$HIGH_WATER_FILE")
fi
if [ -n "$WITHDRAWN_BUILDS" ]; then
    APPCAST_ARGS+=(--withdrawn-builds "$WITHDRAWN_BUILDS")
fi

note "Generating and verifying signed appcast for $TAG build $BUILD"
python3 "$ROOT/Scripts/generate_signed_appcast.py" "${APPCAST_ARGS[@]}"

STAGING_DIR="$WORK_DIR/pages"
mkdir -p "$STAGING_DIR"
cp "$CANDIDATE" "$STAGING_DIR/appcast.xml"
if [ -f "$PAGES_DIR/index.html" ]; then
    cp "$PAGES_DIR/index.html" "$STAGING_DIR/index.html"
fi
python3 "$ROOT/Scripts/verify_pages_snapshot.py" "$STAGING_DIR" --require-appcast >/dev/null

INSTALL_TMP="$PAGES_DIR/.appcast.xml.tmp.$$"
cp "$CANDIDATE" "$INSTALL_TMP"
mv "$INSTALL_TMP" "$EXISTING_FEED"
INSTALL_TMP=""

echo "Packaged $ZIP_PATH"
echo "Updated $EXISTING_FEED"
echo "Next: publish release $TAG, commit/push $PAGES_DIR, then dispatch .github/workflows/pages.yml with snapshot_commit=$(git -C "$PAGES_DIR" rev-parse HEAD 2>/dev/null || echo '<commit>')"
