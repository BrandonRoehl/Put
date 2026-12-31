# Signed Direct upgrade and recovery rehearsal runbook (#97)

This is the reusable maintainer runbook for the required real signed rehearsal. It deliberately contains no fabricated success. Record redacted evidence (toolchain, tags, versions, builds, hashes, verified URLs, results) without clipboard content, credentials, private keys, certificate passwords or personal data. Leave every unexecuted item open on issue #97.

## Prerequisites (manual, outside the repository)

- Disposable Apple Developer team/certificate (Developer ID Application) configured in Xcode Accounts for automatic signing and notarization, plus a temporary or disposable Sparkle Ed25519 key in the login keychain with matching `SUPublicEDKey` replacement in the rehearsal artifact/feed. Never reuse production keys for fixtures and never commit/print secrets.
- Isolated Mac (or disposable VM/test account) with macOS 27, Xcode 27 Accounts configured, a writable Applications location, an isolated `gh-pages` working directory (default `../PutPages`), and network access to an isolated HTTPS feed (or test Pages deployment). Do not point production users at test feeds.
- GitHub `github-pages` environment for the deploy-only Pages workflow, isolated rehearsal tag/notes, Pages configured for GitHub Actions, and `gh-pages`/`release-state` history branches as needed.
- Disposable Registers, custom Register Bins, lock/settings data seeded before upgrade.

## 1. Two increasing signed, notarized, stapled builds

1. Check out a clean reviewed main revision. Record `git rev-parse HEAD`, `xcodebuild -version`, SDK version and `swift --version`.
2. Create isolated rehearsal notes `release-notes/<version>.md`; run `Scripts/package-direct-release.sh --dry-run` first, then signed with the isolated Xcode Accounts setup and an isolated output dir. Confirm Developer ID signature, Hardened Runtime, no `get-task-allow`, no App Sandbox, production APNs, CloudKit container, ticket stapled and Gatekeeper pass.
3. Generate/verify the candidate feed with `Scripts/release-direct.sh --pages-dir <isolated gh-pages checkout>` using the isolated keychain key that matches the rehearsal app's `SUPublicEDKey`. Confirm byte length, SHA-256, enclosure/feed signatures, preserved history and appcast installation. To generate the candidate alone instead, run `Scripts/generate_signed_appcast.py` with the same keychain account.
4. Install the older signed app into a writable Applications directory. Seed disposable Registers, custom Register Bins and settings. Verify marketing version and integer build shown in About/Updates before upgrade.
5. Publish the newer increasing build manually to an isolated release/feed: upload the ZIP/metadata, verify the public asset, commit/push the isolated gh-pages snapshot and dispatch the deploy-only Pages workflow. Keep ZIPs immutable; never overwrite assets or reuse builds.
6. Update through the app (manual action and normal-quit installation). Verify marketing version, build and all seeded data after relaunch; check Registers/Register Bins/order/lock/settings retention.

## 2. Manual update and notification matrix

- Status item manual check and overlay ellipsis check (including menu bar icon hidden), Settings Updates tab action, release notes, View Release History URL, Skip/Remind Later, repeated activation and busy state.
- Verify quiet scheduled discovery at login does not steal focus; first interactive launch authorization prompt works; denial keeps menus/manual checks usable and Open Notification Settings works; login-then-reopen prompts only on first interactive use.
- Verify one notification per new build across relaunch, ready-to-restart coalescing for automatic install, notification click opens current update safely, stale click cannot install an old build, and skip/supersession/opt-out remove matching alerts.
- Verify normal quit installs staged update without forced quit; voluntary restart uses Sparkle's ready-state confirmation.
- Confirm no clipboard or profile data is sent (inspect requests/network logs only as needed, redact).

## 3. Failure and recovery matrix

Exercise and record results for: offline check, invalid/rotated signature, wrong feed app identity, incompatible minimum OS, missing archive, corrupt ZIP, canceled/denied installer authorization. Prove the prior app remains usable in each case.

Then rehearse:
- Withdrawal of a faulty entry by redeploying a known-good signed snapshot or corrected signed feed while preserving published ZIPs and high-water build.
- Recovery after public ZIP exists but feed promotion was interrupted: verify immutable asset and resume only missing promotion via recovery operation.
- Newer forward fix for already cached/installed offers; record limitations of cached offers.
- Concurrent/duplicate tag runs rejected/serialized; stale promotion rejected; Pages CDN delay retries and persistent mismatch restore path.

## 4. Distribution isolation inspection

Independently export/inspect Direct and MAS binaries from the signed artifacts: `Info.plist`, `otool -L` load commands, `codesign -d`, entitlements, embedded frameworks/helpers/XPCServices/resources. Verify MAS has no Sparkle code/framework/helper/SU keys/Updates tab/menu item/update check/local notification prompt, retains App Sandbox, clipboard fallback, CloudKit/APNs capabilities. Exercise MAS with stale Direct preferences. Inspect Direct retains Developer ID, Hardened Runtime, CloudKit/APNs, Sparkle helpers.

## 5. Documentation and closure

Document first-user bootstrap for older non-Sparkle Direct installations via verified manual download. Distinguish isolated rehearsal evidence from live production deployment. Run documented builds/tests/artifact checks and attach redacted summaries only. Leave any check requiring unavailable credentials, hardware or production Pages configuration explicitly open.
