# Builds and distribution

Put is a macOS-only app with two distribution builds. The approved two-build matrix and release process live in [Direct updates](direct-updates.md) and [spec #87](https://github.com/BrandonRoehl/Put/issues/87), with [ADR-0011](../adr/0011-direct-and-mac-app-store-distribution.md) through [ADR-0014](../adr/0014-manual-on-device-direct-releases.md). Direct releases are built, signed and notarized manually on the maintainer's Mac with Xcode Accounts and the keychain Sparkle key; see [release-direct.md](../release-direct.md). Direct Paste support is an independent feature flag, not a distribution channel.

## Build matrix

- **Direct** (`Put` scheme, e.g. Debug and Release-Direct): App Sandbox **off**, Hardened Runtime **on**, Developer ID signing, notarized for release. `PUT_DIRECT_PASTE_SUPPORTED` is defined in both configurations.
- **Mac App Store** (`Put MAS` scheme): App Sandbox **on**, Hardened Runtime **on**. Direct Paste support is forced off. The shared entitlements include `com.apple.security.network.server` for the opt-in loopback MCP listener (alongside `network.client` for CloudKit); the MCP server remains off by default.
- Debug defaults to Direct + Direct Paste support on.

The distribution mode is controlled by the App Sandbox build setting; Direct Paste support is a separate boolean build setting. Configuration mirrors the Noxis pattern: shared `Config/Put.xcconfig` with a gitignored `Local.xcconfig` override for bundle identifier and development team.

## Direct Paste support flag

- When supported: General shows Enable Direct Paste (default on, per the reference screenshot) and Accessibility is requested on the first Direct Paste commit.
- When unsupported: General still shows the Enable Direct Paste row and its normal subtitle, but the row is greyed out, disabled, and completely unwired. Put never calls Accessibility APIs in this build, and every commit takes the clipboard-only path.
- Disabling Direct Paste in the Direct build keeps copy-only commits available; it does not change distribution or update support. The retired Copy-Only experiment was a separate target, not a runtime paste mode.

## Direct updates dependency

- Only the **Put** target links and embeds Sparkle 2.11.2 via Swift Package Manager. `PUT_SPARKLE_SUPPORTED` is defined only for Put in both configurations; Put MAS contains no Sparkle dependency, updater keys, helpers, menu action or update UI.
- `Config/Put.xcconfig` holds the Sparkle Ed25519 public keys (`SPARKLE_PRODUCTION_PUBLIC_ED_KEY` and `SPARKLE_DEV_PUBLIC_ED_KEY`), which `Config/Put-Info.plist` references via build-setting expansion. Direct Release-only Sparkle keys are injected with `PUT_SPARKLE_PRODUCTION_CONFIG`; Direct Debug-only isolated test configuration uses `PUT_SPARKLE_DEBUG_CONFIG`. Put MAS preprocesses to the shared drag declarations with no SU keys.
- Direct Release requires `SUFeedURL` (the verified Pages appcast URL), production `SUPublicEDKey`, `SUVerifyUpdateBeforeExtraction`, `SURequireSignedFeed` and `SURequireFeedBundleIdentifier`; profiling and package updates stay off. Its plist defaults enable daily scheduled checks (86,400 seconds, impatient interval 31 days) with automatic installation off. `Scripts/validate-sparkle-config.sh` rejects missing, placeholder or malformed production values during archive.
- Debug startup is inactive by default with a disabled menu item and a reason. An isolated local test run requires `PUT_SPARKLE_TEST_FEED_URL` (HTTPS loopback only), `PUT_SPARKLE_TEST_PUBLIC_KEY` matching the Debug test key, isolated `SUDefaultsDomain` defaults and `--ui-testing`/hosted tests bypass `PUT_SPARKLE_SUPPORTED` startup. Never use production keys for fixtures.

## Project constraints

- Target platform: macOS only; drop the template's iOS/visionOS platform settings.
- Keep the existing bundle identifier (`com.brandonroehl.Put`) and the macOS 27.0 deployment target unless changed deliberately.
- Concurrency: Swift async/await over main-actor-isolated UI and stores; no Grand Central Dispatch queues.
- Datastore: canonical local SwiftData plus a separate automatic CloudKit projection for sync-eligible data (see ADR-0005). The storage spike (#14) validates the projection before capture schema work; the later sync ticket completes it.
- Sources mirror the Noxis layout (`App/`, `Models/`, `Stores/`, `Support/`, `Views/`), formatting is 4 spaces / 100 columns (`swift-format`), and Swift files aim to stay at or under 200 lines.

## Out of scope

- iPhone/iPad/visionOS builds and TestFlight workflows.
