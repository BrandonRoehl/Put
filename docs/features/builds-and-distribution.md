# Builds and distribution

Put is a macOS-only app with two distribution builds. The approved two-build matrix and release workflow live in [Direct updates](direct-updates.md) and [spec #87](https://github.com/BrandonRoehl/Put/issues/87), with [ADR-0011](../adr/0011-direct-and-mac-app-store-distribution.md) through [ADR-0013](../adr/0013-signed-direct-releases-on-github-pages.md). Direct Paste support is an independent feature flag, not a distribution channel.

## Build matrix

- **Direct** (`Put` scheme, e.g. Debug and Release-Direct): App Sandbox **off**, Hardened Runtime **on**, Developer ID signing, notarized for release. `PUT_DIRECT_PASTE_SUPPORTED` is defined in both configurations.
- **Mac App Store** (`Put MAS` scheme): App Sandbox **on**, Hardened Runtime **on**. Direct Paste support is forced off. The shared entitlements include `com.apple.security.network.server` for the opt-in loopback MCP listener (alongside `network.client` for CloudKit); the MCP server remains off by default.
- Debug defaults to Direct + Direct Paste support on.

The distribution mode is controlled by the App Sandbox build setting; Direct Paste support is a separate boolean build setting. Configuration mirrors the Noxis pattern: shared `Config/Put.xcconfig` with a gitignored `Local.xcconfig` override for bundle identifier and development team.

## Direct Paste support flag

- When supported: General shows Enable Direct Paste (default on, per the reference screenshot) and Accessibility is requested on the first Direct Paste commit.
- When unsupported: General still shows the Enable Direct Paste row and its normal subtitle, but the row is greyed out, disabled, and completely unwired. Put never calls Accessibility APIs in this build, and every commit takes the clipboard-only path.
- Disabling Direct Paste in the Direct build keeps copy-only commits available; it does not change distribution or update support. The retired Copy-Only experiment was a separate target, not a runtime paste mode.

## Project constraints

- Target platform: macOS only; drop the template's iOS/visionOS platform settings.
- Keep the existing bundle identifier (`com.brandonroehl.Put`) and the macOS 27.0 deployment target unless changed deliberately.
- Concurrency: Swift async/await over main-actor-isolated UI and stores; no Grand Central Dispatch queues.
- Datastore: canonical local SwiftData plus a separate automatic CloudKit projection for sync-eligible data (see ADR-0005). The storage spike (#14) validates the projection before capture schema work; the later sync ticket completes it.
- Sources mirror the Noxis layout (`App/`, `Models/`, `Stores/`, `Support/`, `Views/`), formatting is 4 spaces / 100 columns (`swift-format`), and Swift files aim to stay at or under 200 lines.

## Out of scope

- iPhone/iPad/visionOS builds and TestFlight workflows.
