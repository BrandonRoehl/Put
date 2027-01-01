#!/bin/sh
# Rejects missing, placeholder, or insecure production Sparkle configuration at archive time.
set -eu

if [ "${ACTION:-}" != "archive" ]; then
    exit 0
fi

if [ "${CONFIGURATION:-}" != "Release" ]; then
    echo "error: Sparkle release validation requires the Release configuration (got '${CONFIGURATION:-}')." >&2
    exit 1
fi

plist_source="${SRCROOT:-.}/Config/Put-Info.plist"
expanded="$(xcrun clang -E -P -x c -DPUT_SPARKLE_SUPPORTED=1 "$plist_source")"
work_dir="${DERIVED_FILE_DIR:-${TMPDIR:-/tmp}}"
mkdir -p "$work_dir"
expanded_plist="$work_dir/sparkle-production-Info.plist"
printf '%s\n' "$expanded" > "$expanded_plist"
trap 'rm -f "$expanded_plist"' EXIT

plist_value() {
    /usr/libexec/PlistBuddy -c "Print :$1" "$expanded_plist" 2>/dev/null || true
}

xcconfig_value() {
    awk -F ' = ' -v key="$1" '
        /^[[:space:]]*\/\// { next }
        {
            name = $1
            sub(/^[[:space:]]+/, "", name)
            sub(/[[:space:]]+$/, "", name)
            if (name != key) next
            value = $2
            sub(/^[[:space:]]+/, "", value)
            sub(/[[:space:]]+$/, "", value)
            print value
            exit
        }
    ' "${SRCROOT:-.}/Config/Put.xcconfig"
}

resolve_build_setting() {
    value="$1"
    case "$value" in
        '$('*')')
            setting="${value#\$(}"
            setting="${setting%)}"
            value="$(printenv "$setting" 2>/dev/null || true)"
            if [ -z "$value" ]; then
                value="$(xcconfig_value "${setting}[config=Release]")"
            fi
            ;;
    esac
    printf '%s' "$value"
}

expected_feed="https://brandonroehl.github.io/Put/appcast.xml"
feed="$(plist_value SUFeedURL)"
key="$(resolve_build_setting "$(plist_value SUPublicEDKey)")"
expected_key="$(xcconfig_value 'SPARKLE_PUBLIC_ED_KEY[config=Release]')"

if [ "$feed" != "$expected_feed" ]; then
    echo "error: SUFeedURL must be exactly $expected_feed for direct releases (got '${feed:-<missing>}')." >&2
    exit 1
fi

case "$key" in
    ""|REPLACE_WITH_SPARKLE_ED25519_PUBLIC_KEY|*PLACEHOLDER*|*REPLACE*|'$('*')')
        echo "error: SUPublicEDKey is missing or still a placeholder. Provision the production Sparkle public key before archiving." >&2
        exit 1
        ;;
esac

if [ -z "$expected_key" ] || [ "$key" != "$expected_key" ]; then
    echo "error: SUPublicEDKey must resolve to SPARKLE_PUBLIC_ED_KEY[config=Release] from Config/Put.xcconfig." >&2
    exit 1
fi

decoded_length="$(printf '%s' "$key" | /usr/bin/base64 -D 2>/dev/null | wc -c | tr -d ' ')"
if [ "$decoded_length" != "32" ]; then
    echo "error: SUPublicEDKey must decode to a 32-byte Ed25519 public key." >&2
    exit 1
fi

for setting in SUVerifyUpdateBeforeExtraction SURequireSignedFeed SURequireFeedBundleIdentifier; do
    value="$(plist_value "$setting")"
    if [ "$value" != "true" ]; then
        echo "error: $setting must be enabled for direct releases." >&2
        exit 1
    fi
done

for setting in SUEnableSystemProfiling SUAllowsPackageUpdates; do
    value="$(plist_value "$setting")"
    if [ "$value" != "false" ]; then
        echo "error: $setting must stay disabled for direct releases." >&2
        exit 1
    fi
done
