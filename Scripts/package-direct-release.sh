#!/bin/bash
# Reproducible Direct release packaging. --dry-run validates and archives unsigned
# without producing a releasable artifact; signed mode notarizes, staples and verifies.
set -euo pipefail

DRY_RUN=0
OUTPUT_DIR=""
while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=1; shift ;;
        --output-dir) OUTPUT_DIR="${2:-}"; shift 2 ;;
        -h|--help)
            echo "usage: $0 [--dry-run] [--output-dir <dir>]"
            exit 0
            ;;
        *) echo "error: unknown argument: $1" >&2; exit 2 ;;
    esac
done

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

fail() { echo "error: $*" >&2; exit 1; }
note() { echo "==> $*"; }

require() { command -v "$1" >/dev/null 2>&1 || fail "missing required command: $1"; }

require xcodebuild
require xcrun
require git
require ditto
require codesign
require /usr/libexec/PlistBuddy
require plutil

TOOLCHAIN_VERSION="$(xcodebuild -version | tr '\n' ' ' | sed 's/  */ /g; s/ $//')"
SDK_VERSION="$(xcrun --show-sdk-version --sdk macosx)"
case "$SDK_VERSION" in
    27.*) ;;
    *) fail "compatible macOS 27 SDK required (found $SDK_VERSION)" ;;
esac
XCODE_MAJOR="$(xcodebuild -version | awk 'NR==1 { split($2, v, "."); print v[1] }')"
[ "$XCODE_MAJOR" = "27" ] || fail "compatible Xcode 27 toolchain required (found $TOOLCHAIN_VERSION)"
note "Toolchain: $TOOLCHAIN_VERSION; macOS SDK $SDK_VERSION"

if [ -n "$(git status --porcelain --untracked-files=normal)" ]; then
    fail "release packaging requires a clean checkout (commit or remove pending changes)"
fi
SOURCE_SHA="$(git rev-parse HEAD)"

BUNDLE_ID="${PUT_BUNDLE_ID:-com.brandonroehl.Put}"
TEAM_ID="${PUT_TEAM_ID:-V7JGZY6Z4Z}"
EXPECTED_ARCHS="${PUT_ARCHS:-arm64}"
MIN_OS="${PUT_MIN_OS:-27.0}"
[ "$BUNDLE_ID" = "com.brandonroehl.Put" ] || fail "unexpected bundle identifier: $BUNDLE_ID"
[ "$TEAM_ID" = "V7JGZY6Z4Z" ] || fail "unexpected development team: $TEAM_ID"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/put-release.XXXXXX")"
chmod 700 "$WORK_DIR"
CLEAN_SOURCE="$WORK_DIR/source"
DERIVED_DATA="$WORK_DIR/DerivedData"
ARCHIVE_PATH="$WORK_DIR/Put.xcarchive"
EXPORT_PATH="$WORK_DIR/export"
TMP_KEYCHAIN=""
ORIGINAL_KEYCHAINS=""

cleanup() {
    if [ -n "$TMP_KEYCHAIN" ]; then
        security delete-keychain "$TMP_KEYCHAIN" >/dev/null 2>&1 || true
    fi
    if [ -n "$ORIGINAL_KEYCHAINS" ]; then
        # shellcheck disable=SC2086
        security list-keychains -d user -s $ORIGINAL_KEYCHAINS >/dev/null 2>&1 || true
    fi
    rm -rf "$WORK_DIR"
}
trap cleanup EXIT

mkdir -p "$CLEAN_SOURCE" "$EXPORT_PATH"
git archive --format=tar "$SOURCE_SHA" | tar -x -C "$CLEAN_SOURCE"
[ ! -e "$CLEAN_SOURCE/Config/Local.xcconfig" ] || fail "gitignored Local.xcconfig leaked into clean source"
[ ! -e "$CLEAN_SOURCE/build" ] || fail "stale build output leaked into clean source"

note "Reading resolved Release build settings from clean snapshot"
SETTINGS_FILE="$WORK_DIR/build-settings.txt"
xcodebuild -project "$CLEAN_SOURCE/Put.xcodeproj" -scheme Put -configuration Release \
    -destination 'platform=macOS' -derivedDataPath "$DERIVED_DATA" \
    -showBuildSettings > "$SETTINGS_FILE"

setting() {
    awk -F ' = ' -v key="$1" '$1 ~ ("^[[:space:]]*" key "[[:space:]]*$") { print $2; exit }' "$SETTINGS_FILE"
}

RESOLVED_BUNDLE="$(setting PRODUCT_BUNDLE_IDENTIFIER)"
RESOLVED_TEAM="$(setting DEVELOPMENT_TEAM)"
RESOLVED_VERSION="$(setting MARKETING_VERSION)"
RESOLVED_BUILD="$(setting CURRENT_PROJECT_VERSION)"
RESOLVED_MIN_OS="$(setting MACOSX_DEPLOYMENT_TARGET)"
RESOLVED_SANDBOX="$(setting ENABLE_APP_SANDBOX)"
RESOLVED_RUNTIME="$(setting ENABLE_HARDENED_RUNTIME)"

[ "$RESOLVED_BUNDLE" = "$BUNDLE_ID" ] || fail "bundle identifier mismatch: $RESOLVED_BUNDLE"
[ "$RESOLVED_TEAM" = "$TEAM_ID" ] || fail "team mismatch: $RESOLVED_TEAM"
[[ "$RESOLVED_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "market version must be MAJOR.MINOR.PATCH (found $RESOLVED_VERSION)"
[[ "$RESOLVED_BUILD" =~ ^[1-9][0-9]*$ ]] || fail "build must be a positive integer (found $RESOLVED_BUILD)"
[ "$RESOLVED_MIN_OS" = "$MIN_OS" ] || fail "minimum OS mismatch: $RESOLVED_MIN_OS (expected $MIN_OS)"
[ "$RESOLVED_SANDBOX" = "NO" ] || fail "Direct build must not enable App Sandbox"
[ "$RESOLVED_RUNTIME" = "YES" ] || fail "Direct build must enable Hardened Runtime"

ARTIFACT_NAME="Put-${RESOLVED_VERSION}-${RESOLVED_BUILD}.zip"
if [ -z "$OUTPUT_DIR" ]; then
    OUTPUT_DIR="$ROOT/build/direct-release"
fi
mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"
FINAL_ZIP="$OUTPUT_DIR/$ARTIFACT_NAME"

if [ "$DRY_RUN" -eq 1 ]; then
    note "DRY RUN: building and archiving unsigned Put Release; no releasable artifact will be produced"
    xcodebuild -project "$CLEAN_SOURCE/Put.xcodeproj" -scheme Put -configuration Release \
        -destination 'platform=macOS' -derivedDataPath "$DERIVED_DATA" \
        -archivePath "$ARCHIVE_PATH" -allowProvisioningUpdates=NO \
        CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO archive >/dev/null
    APP="$ARCHIVE_PATH/Products/Applications/Put.app"
    [ -d "$APP" ] || fail "dry-run archive did not produce Put.app"
    verify_unsigned_metadata() {
        local app="$1"
        local plist="$app/Contents/Info.plist"
        [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")" = "$BUNDLE_ID" ] || fail "dry-run bundle id mismatch"
        [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")" = "$RESOLVED_VERSION" ] || fail "dry-run version mismatch"
        [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist")" = "$RESOLVED_BUILD" ] || fail "dry-run build mismatch"
        [ "$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$plist")" = "$RESOLVED_MIN_OS" ] || fail "dry-run minimum OS mismatch"
        local archs
        archs="$(lipo -archs "$app/Contents/MacOS/Put" | xargs)"
        [ "$archs" = "$EXPECTED_ARCHS" ] || fail "architecture mismatch: $archs (expected $EXPECTED_ARCHS)"
    }
    verify_unsigned_metadata "$APP"
    echo "DRY RUN COMPLETE: unsigned archive validated (no ZIP, notarization, or release artifact produced)"
    echo "Would package Put-${RESOLVED_VERSION}-${RESOLVED_BUILD}.zip for source $SOURCE_SHA"
    exit 0
fi

PROFILE_SPECIFIER="${PUT_PROVISIONING_PROFILE_SPECIFIER:-}"
NOTARY_PROFILE="${PUT_NOTARY_PROFILE:-}"
[ -n "$PROFILE_SPECIFIER" ] || fail "PUT_PROVISIONING_PROFILE_SPECIFIER is required for signed packaging"
[ -n "$NOTARY_PROFILE" ] || fail "PUT_NOTARY_PROFILE is required for signed packaging"

if [ -n "${PUT_CERTIFICATE_P12:-}" ]; then
    [ -n "${PUT_CERTIFICATE_PASSWORD:-}" ] || fail "PUT_CERTIFICATE_PASSWORD is required with PUT_CERTIFICATE_P12"
    [ -n "${PUT_KEYCHAIN_PASSWORD:-}" ] || fail "PUT_KEYCHAIN_PASSWORD is required with PUT_CERTIFICATE_P12"
    TMP_KEYCHAIN="$WORK_DIR/build.keychain-db"
    ORIGINAL_KEYCHAINS="$(security list-keychains -d user | tr -d '"' | tr '\n' ' ')"
    security create-keychain -p "$PUT_KEYCHAIN_PASSWORD" "$TMP_KEYCHAIN"
    security set-keychain-settings -lut 21600 "$TMP_KEYCHAIN"
    security unlock-keychain -p "$PUT_KEYCHAIN_PASSWORD" "$TMP_KEYCHAIN"
    security import "$PUT_CERTIFICATE_P12" -P "$PUT_CERTIFICATE_PASSWORD" -A -t cert -f pkcs12 -k "$TMP_KEYCHAIN"
    security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$PUT_KEYCHAIN_PASSWORD" "$TMP_KEYCHAIN" >/dev/null
    security list-keychains -d user -s "$TMP_KEYCHAIN" $ORIGINAL_KEYCHAINS
fi

note "Archiving Direct Release from clean source $SOURCE_SHA"
xcodebuild -project "$CLEAN_SOURCE/Put.xcodeproj" -scheme Put -configuration Release \
    -destination 'platform=macOS' -derivedDataPath "$DERIVED_DATA" \
    -archivePath "$ARCHIVE_PATH" \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="Developer ID Application" \
    DEVELOPMENT_TEAM="$TEAM_ID" \
    PROVISIONING_PROFILE_SPECIFIER="$PROFILE_SPECIFIER" \
    OTHER_CODE_SIGN_FLAGS="--timestamp" \
    archive >/dev/null

EXPORT_PLIST="$WORK_DIR/ExportOptions.plist"
cat > "$EXPORT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>developer-id</string>
    <key>signingStyle</key><string>manual</string>
    <key>signingCertificate</key><string>Developer ID Application</string>
    <key>teamID</key><string>${TEAM_ID}</string>
    <key>destination</key><string>export</string>
    <key>provisioningProfiles</key>
    <dict>
        <key>${BUNDLE_ID}</key><string>${PROFILE_SPECIFIER}</string>
    </dict>
</dict>
</plist>
PLIST

note "Exporting Developer ID signed Put.app"
xcodebuild -exportArchive -archivePath "$ARCHIVE_PATH" -exportPath "$EXPORT_PATH" \
    -exportOptionsPlist "$EXPORT_PLIST" >/dev/null
APP="$EXPORT_PATH/Put.app"
[ -d "$APP" ] || fail "export did not produce Put.app"

verify_signed_app() {
    local app="$1"
    [ -d "$app" ] || fail "missing app at $app"
    [ -f "$app/Contents/Info.plist" ] || fail "missing Info.plist"
    [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" = "$BUNDLE_ID" ] || fail "bundle identifier mismatch in signed app"
    [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")" = "$RESOLVED_VERSION" ] || fail "version mismatch in signed app"
    [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist")" = "$RESOLVED_BUILD" ] || fail "build mismatch in signed app"
    [ "$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$app/Contents/Info.plist")" = "$RESOLVED_MIN_OS" ] || fail "minimum OS mismatch in signed app"
    case "$(lipo -archs "$app/Contents/MacOS/Put" | xargs)" in
        "$EXPECTED_ARCHS") ;;
        *) fail "architecture mismatch in signed app" ;;
    esac

    codesign --verify --deep --strict --verbose=2 "$app" 2>/dev/null || fail "codesign verification failed"
    local details
    details="$(codesign -dv --verbose=4 "$app" 2>&1)"
    echo "$details" | grep -q 'Authority=Developer ID Application' || fail "app is not signed with Developer ID Application"
    echo "$details" | grep -q "TeamIdentifier=$TEAM_ID" || fail "signed app team mismatch"
    echo "$details" | grep -q 'flags=.*runtime' || fail "Hardened Runtime flag missing"
    if echo "$details" | grep -qi 'get-task-allow'; then fail "debug signing leaked into signed app"; fi

    local entitlement_file="$WORK_DIR/entitlements.plist"
    codesign -d --entitlements :- "$app" > "$entitlement_file" 2>/dev/null
    local app_id
    app_id="$(/usr/libexec/PlistBuddy -c 'Print :com.apple.application-identifier' "$entitlement_file" 2>/dev/null || true)"
    [ "$app_id" = "$TEAM_ID.$BUNDLE_ID" ] || fail "effective application identifier mismatch: ${app_id:-missing}"
    if /usr/libexec/PlistBuddy -c 'Print :com.apple.security.get-task-allow' "$entitlement_file" 2>/dev/null | grep -qi true; then
        fail "effective entitlements include get-task-allow"
    fi
    if /usr/libexec/PlistBuddy -c 'Print :com.apple.security.app-sandbox' "$entitlement_file" 2>/dev/null | grep -qi true; then
        fail "Direct app must not include App Sandbox entitlement"
    fi
    local aps
    aps="$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.aps-environment' "$entitlement_file" 2>/dev/null || true)"
    [ "$aps" = "production" ] || fail "APNs environment must be production (found ${aps:-missing})"
    local services containers
    services="$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.icloud-services' "$entitlement_file" 2>/dev/null || true)"
    containers="$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.icloud-container-identifiers' "$entitlement_file" 2>/dev/null || true)"
    echo "$services" | grep -q CloudKit || fail "CloudKit service entitlement missing"
    echo "$containers" | grep -q 'iCloud.com.brandonroehl.Put' || fail "iCloud container entitlement missing"

    local profile="$app/Contents/embedded.provisionprofile"
    [ -f "$profile" ] || fail "embedded distribution provisioning profile missing"
    local decoded="$WORK_DIR/profile.plist"
    security cms -D -i "$profile" > "$decoded" 2>/dev/null || fail "could not decode embedded provisioning profile"
    local profile_aps
    profile_aps="$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.developer.aps-environment' "$decoded" 2>/dev/null || true)"
    [ "$profile_aps" = "production" ] || fail "provisioning profile is not a production distribution profile"

    spctl --assess --type execute --verbose=4 "$app" 2>/dev/null || fail "Gatekeeper assessment failed"
    plutil -extract LSUIElement raw -o - "$app/Contents/Info.plist" | grep -q true || fail "shared LSUIElement setting missing"
    plutil -extract UISupportsDynamicType raw -o - "$app/Contents/Info.plist" | grep -q true || fail "shared plist content missing"
    plutil -extract UTExportedTypeDeclarations.0.UTTypeIdentifier raw -o - "$app/Contents/Info.plist" | grep -q 'com.brandonroehl.Put.dragPayload' || fail "shared drag declaration missing"
}

verify_signed_app "$APP"

note "Submitting temporary notarization archive"
TEMP_ZIP="$WORK_DIR/Put-notarization.zip"
(cd "$EXPORT_PATH" && ditto -c -k --sequesterRsrc --keepParent Put.app "$TEMP_ZIP")
NOTARY_LOG="$WORK_DIR/notarytool.plist"
xcrun notarytool submit "$TEMP_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait --output-format plist > "$NOTARY_LOG"
NOTARY_STATUS="$(plutil -extract status raw -o - "$NOTARY_LOG" 2>/dev/null || true)"
[ "$NOTARY_STATUS" = "Accepted" ] || fail "notarization did not succeed (status: ${NOTARY_STATUS:-unknown})"

xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
codesign --verify --deep --strict --verbose=2 "$APP" 2>/dev/null || fail "codesign verification failed after stapling"

note "Creating final distribution ZIP (never stapled or re-signed)"
(cd "$EXPORT_PATH" && ditto -c -k --sequesterRsrc --keepParent Put.app "$FINAL_ZIP")

VERIFY_DIR="$WORK_DIR/extracted"
mkdir -p "$VERIFY_DIR"
ditto -x -k "$FINAL_ZIP" "$VERIFY_DIR"
[ -d "$VERIFY_DIR/Put.app" ] || fail "final ZIP does not contain top-level Put.app"
[ "$(find "$VERIFY_DIR" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')" = "1" ] || fail "final ZIP contains unexpected top-level entries"
verify_signed_app "$VERIFY_DIR/Put.app"
xcrun stapler validate "$VERIFY_DIR/Put.app"

BYTE_LENGTH="$(stat -f '%z' "$FINAL_ZIP")"
SHA256="$(shasum -a 256 "$FINAL_ZIP" | awk '{print $1}')"
PUBLIC_KEY="$(plutil -extract SUPublicEDKey raw -o - "$APP/Contents/Info.plist")"
cat > "$OUTPUT_DIR/$ARTIFACT_NAME.metadata" <<META
version=${RESOLVED_VERSION}
build=${RESOLVED_BUILD}
source_sha=${SOURCE_SHA}
artifact=${ARTIFACT_NAME}
byte_length=${BYTE_LENGTH}
sha256=${SHA256}
public_key=${PUBLIC_KEY}
toolchain=${TOOLCHAIN_VERSION}
sdk=${SDK_VERSION}
META

echo "Packaged $FINAL_ZIP"
echo "Version: $RESOLVED_VERSION ($RESOLVED_BUILD)"
echo "Source: $SOURCE_SHA"
echo "Bytes: $BYTE_LENGTH"
echo "SHA-256: $SHA256"
