# Direct updates

[Parent spec #87](https://github.com/BrandonRoehl/Put/issues/87) defines the approved target behavior. The numbered issues track delivery. This guide supersedes the Updater exclusion in the original distribution scope. The repository ships only the two builds in the matrix below: Put (Direct) and Put MAS.

Read [distribution](../adr/0011-direct-and-mac-app-store-distribution.md), [reminders](../adr/0012-sparkle-and-gentle-update-reminders.md), [release trust](../adr/0013-signed-direct-releases-on-github-pages.md) and [manual on-device releases](../adr/0014-manual-on-device-direct-releases.md). Preserve [local settings](../adr/0005-local-first-swiftdata-with-cloudkit-sync-split.md), [actor ownership](../adr/0006-structured-concurrency-and-actor-ownership.md) and [commit behavior](../adr/0007-single-flight-register-commits-and-direct-paste.md).

## Implementation order

| Issue | Deliverable | Blocked by |
| --- | --- | --- |
| [#88](https://github.com/BrandonRoehl/Put/issues/88) | Retire Copy-Only | None |
| [#89](https://github.com/BrandonRoehl/Put/issues/89) | Direct integration and manual checks | #88 |
| [#90](https://github.com/BrandonRoehl/Put/issues/90) | Quiet background discovery | #89 |
| [#91](https://github.com/BrandonRoehl/Put/issues/91) | Updates tab | #90 |
| [#92](https://github.com/BrandonRoehl/Put/issues/92) | Local notifications | #91 |
| [#93](https://github.com/BrandonRoehl/Put/issues/93) | Signed packaging | #88 |
| [#94](https://github.com/BrandonRoehl/Put/issues/94) | Signed appcast | #89, #93 |
| [#95](https://github.com/BrandonRoehl/Put/issues/95) | Pages publishing | #94 |
| [#96](https://github.com/BrandonRoehl/Put/issues/96) | Tagged release automation | #92, #95 |
| [#97](https://github.com/BrandonRoehl/Put/issues/97) | Signed upgrade and recovery rehearsal | #96 |

## Build boundary

| Check | Put | Put MAS |
| --- | --- | --- |
| Hardened Runtime / App Sandbox | on / off | on / on |
| PUT_DIRECT_PASTE_SUPPORTED | defined | absent |
| PUT_SPARKLE_SUPPORTED | defined | absent |
| Sparkle product, updater keys and update UI | Direct only | absent |
| CloudKit, APNs and existing network entitlements | preserve | preserve |

Remove the experimental target and scheme in #88. Keep plain clipboard commits when Direct Paste is off or unavailable. Check target membership in `Put.xcodeproj/project.xcproj`. Preserve the synchronized shared source folder. Use an explicit compilation condition around Direct-only declarations and call sites or separate target membership. A Swift condition defined with a value of NO can still count as present.

Pin [Sparkle 2.11.2](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.2) through Swift Package Manager. Keep the same version for signing tools. The project shares `Config/Put-Info.plist` and generates plist values. Retain shared content, including exported types, and inspect each finished bundle. An empty SUFeedURL in MAS still fails isolation. Avoid literal double slashes in xcconfig URLs because they introduce comments. Check the resolved HTTPS string.

Both schemes produce Put.app with the same identifier. Build in separate derived data and archive locations. Inventory nested code and inspect processed plists, load commands, signatures and entitlements. A passing hosted Put test does not inspect MAS. Keep fixture installs and notification permissions on an isolated test account or VM.

## Composition and API boundaries

1. Use `AppDelegate+Composition.swift` for normal startup. Respect the UI-test early return and hosted unit tests. Register a retained local notification delegate before launch completes. Defer authorization until an interactive launch or first interactive reopen. Keep App Intents, previews and login initialization free of permission dialogs.
2. Retain one MainActor controller for the app lifetime, independent of windows and status item visibility. Inject a Sparkle adapter and notification service. Set delegates before starting SPUStandardUpdaterController exactly once. Keep strong references to delegates where APIs retain them weakly. Remove observations and cancel owned work on teardown.
3. Expose a single observable presentation to AppMenuController and SettingsSceneModel. Copy build, display version and stage from callbacks. Keep framework objects on their owning executor. Track the origin of a check separately from whether an offer is actionable. Use Sparkle's user-initiated state where available.
4. Start production scheduling only after quiet reminders work. Default Debug to inactive. Require explicit test-only HTTPS loopback feed and test public key, isolated defaults and an isolated identity for install rehearsals. A missing Debug configuration shows a disabled action with a reason. Never allow a Release environment variable to redirect a feed.
5. Put owns presentation. Sparkle owns checking, compatibility, skipping, comparison, installation and relaunch. Use [SPUUpdater](https://sparkle-project.org/documentation/api-reference/Classes/SPUUpdater.html) and [gentle reminders](https://sparkle-project.org/documentation/gentle-reminders/). Do not create a second network client, timer or installer in the app.

## Presentation and transitions

Insert one action below About Put, before its separator. The status item and ellipsis share `AppMenuController.makeMenu()`. Set target, selector and enabled state explicitly because automatic enabling is off. Keep the Settings action synchronized. Use the following precedence for a valid session.

| Signal | Action | Behavior |
| --- | --- | --- |
| Sparkle confirms a staged install can resume | Restart to Update to 1.3.0… | Resume standard installation UI after explicit selection |
| Eligible deferred offer | Update to 1.3.0… | Bring forward the pending Sparkle offer |
| Check underway with no offer | Checking for Updates… | Disabled |
| Idle, current or recoverable error | Check for Updates… | Start an explicit check when allowed |
| Startup unavailable | Check for Updates… | Disabled with explanation in Settings |

- Use displayVersionString for the example 1.3.0 and versionString for the build identity. Never compare marketing strings lexicographically. A download callback alone cannot establish install readiness. During uninterruptible work respect Sparkle's actual permissions.
- Declare gentle reminder support. For ordinary scheduled offers return false from the standard driver's scheduled presentation decision even at immediate focus. Handle the offer in its will-handle callback. Retain an actionable route to standard UI even when notifications are disabled. Let explicit checks and required authorization reach Sparkle.
- Re-read canCheckForUpdates at activation. A running session can still accept an explicit request. Call onMenuAction once to dismiss the overlay, revalidate and invoke the standard controller's checkForUpdates action. Avoid duplicate invocations from simultaneous clicks. Do not suppress a resumable offer with a blanket sessionInProgress guard.
- On user attention remove the delivered alert. Distinguish Later from Skip and an actual installation from session completion. Clear a superseded offer, skipped version or authoritative no-update result. A transport failure cannot prove the app is current. Discard stale session callbacks and rebuild live eligibility after launch. A manual check can surface a skipped version again.
- Maintain a generation for reminder work. Capture generation and build before suspension. Revalidate settings, permission, build and generation before and after submitting. If a stale submission succeeded, remove its own request without touching a newer one. Keep notification callbacks single-completion and UI mutations on MainActor.

## Updates tab

Append Updates after MCP through `SettingsTab` and `SettingsSceneView`, using the existing native tab helper. Retain raw identifiers. Resolve an invalid SettingsSelectedTab to General. Check the minimum 520 × 420 size with keyboard navigation. Provide scrolling when necessary.

| Control | Contract |
| --- | --- |
| Installed version and build | Read from the installed bundle. Show truthful status and localized last check or Never |
| Primary action | Same action and availability as the menu even when scheduling is off |
| Automatically check for updates | Default on in production. Bind to automaticallyChecksForUpdates |
| Check frequency | updateCheckInterval in seconds. Hourly 3600, Daily 86400 default, Weekly 604800, Monthly 2592000 (30 days) |
| Automatically download and install updates | Default off. Bind to automaticallyDownloadsUpdates. Explain installation on quit |
| Notify me when updates are available | Default on subject to authorization. Offer Open Notification Settings… when denied |
| View Release History | Open [GitHub Releases](https://github.com/BrandonRoehl/Put/releases) |

Use plist defaults and observe Sparkle preferences, including changes from Sparkle dialogs. Never overwrite user choices at startup. Set SUScheduledImpatientCheckInterval above 30 days, for example 31 days. Disable dependent controls while scheduling is off. Preserve frequency and distinguish pending installation from future scheduling. Never force quit to complete an automatic update. Keep profiling off. No preference or notification record belongs in the CloudKit projection.

## Local alerts

Request alert access when undetermined during interactive use. Refresh system authorization on activation. Preserve APNs for CloudKit in both products. Local update notifications require no extra push entitlement. Never request access from MAS.

- For a scheduled offer use “Put 1.3.0 is available” and “Click to review and install the update.” For automatic installation prefer a single ready-to-restart alert once staged. Fall back to the actionable offer if interaction is required. Never emit a second banner for the same build.
- Namespace requests by build. Serialize concurrent adds and persist accepted build identities locally. Reconcile delivered and pending requests on launch. A failed add is retryable. Do not replay manual results or clear unrelated notifications.
- On skip, replacement, installation or opt-out cancel obsolete reminders. A click routes through the current controller. Queue at most one intent during cold launch. Recheck eligibility when stale, never execute an installation instruction or URL from notification data.

## Release contract

1. Review a clean main revision, a stable tag such as v1.3.0, matching MARKETING_VERSION, increasing integer CURRENT_PROJECT_VERSION such as 43, and human-authored versioned Markdown. Reject reused or withdrawn builds. Keep a high-water mark independent of the currently served entries.
2. Verify a compatible macOS 27 toolchain. Run both builds and Put tests. Check the production bundle ID, team, architecture, deployment target and signed entitlements. Account for the shared development APNs setting during distribution export.
3. Build, sign and notarize on the maintainer's Mac with Xcode automatic signing and Xcode Accounts: archive Direct Release, export Developer ID with `destination=upload`, wait for `xcodebuild -exportNotarizedApp`, staple and validate the app. Package the final Put-1.3.0-43.zip with `ditto -c -k --sequesterRsrc --keepParent`. Extract and verify the app and nested signatures. Record length and SHA-256. From here onward use identical bytes. No custom provisioning profiles or CI credential environment variables are used.
4. Use the pinned [Sparkle tools](https://sparkle-project.org/documentation/publishing/) via `Scripts/release-direct.sh` or `Scripts/generate_signed_appcast.py` to sign the archive and final feed, reading the production key from the login keychain. Require SUPublicEDKey, SUVerifyUpdateBeforeExtraction, SURequireSignedFeed and SURequireFeedBundleIdentifier with the real bundle identifier. Preserve old enclosure URLs, embed escaped notes, disable deltas, and sign after all edits. Test key mismatch, expiry and rotation behavior against the pinned client. Keep production private keys only in the login keychain with an independent encrypted recovery copy.
5. Publish a verified stable GitHub Release manually with the ZIP, metadata and reviewed notes. Fetch the public ZIP anonymously and verify bytes and signature. Only then promote the signed feed updated in the `../PutPages` checkout. Expected URL is `https://brandonroehl.github.io/Put/appcast.xml`. Confirm actual Pages origin and redirects before embedding it in a shipped client.
6. Store public feed history on gh-pages and commit/push the updated appcast to the gh-pages branch. Dispatch `.github/workflows/pages.yml` manually with the verified snapshot commit to use [explicit Pages deployment](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site). A workflow token push alone cannot trigger branch publishing. Check live bytes with bounded retries. Track the verified deployment separately from branch HEAD.

## Failure and recovery checks

| Failure | Required result |
| --- | --- |
| Missing Xcode account/signing, mismatched tag, bad signature or failed notarization | Stop before production promotion. Keep credentials out of artifacts and logs |
| ZIP public, feed promotion interrupted | Retain old feed. Reverify the existing immutable asset and resume only missing steps |
| Concurrent or delayed release | Serialize manually, re-read history and reject stale promotion |
| Bad Pages response | Fail visibly and restore verified bytes if a previous deployment exists. Never seed a fake first release |
| Defective release | Withdraw from feed while preserving history and ZIP. Ship a higher build for installed users |
| No prior Sparkle client | Document manual bootstrap via the verified Direct download |

Exercise fake callbacks without sleeps and run the [repository checks](../agents/implementation.md). A signed two-version rehearsal must cover both user-initiated and normal-quit installation, data retention, notification permission and failure recovery. Keep rehearsal credentials separate and record missing manual evidence on the owning issue.
