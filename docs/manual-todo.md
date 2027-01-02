# Human manual checklist — Direct updates (#87)

Use this as the human-only follow-up list. Automated code/tooling for #88–#96 is already in place; **#97 stays open until the signed rehearsal and manual checks below are actually performed**. Do not paste secrets, private keys, certificate passwords, or personal clipboard content into issues or committed files.

Reference guides: [release-direct.md](release-direct.md), [release-rehearsal.md](release-rehearsal.md), [direct-updates.md](features/direct-updates.md).

## 1. One-time maintainer and GitHub setup

- [ ] Confirm a macOS 27 toolchain is available on the release Mac (Xcode 27 + macOS 27 SDK).
- [ ] Create the production Sparkle Ed25519 key **once** with the pinned 2.11.2 `generate_keys --account ed25519` tool. Keep the private key in the login keychain plus an independent encrypted backup.
- [ ] Confirm `SPARKLE_PUBLIC_ED_KEY[config=Release]` in `Config/Put.xcconfig` (referenced by `Config/Put-Info.plist`) matches the keychain key and commit it. Do not commit the private key.
- [ ] Confirm `Scripts/validate-sparkle-config.sh` accepts the real key and still rejects placeholders/missing values.
- [ ] Configure Xcode Accounts on the release Mac with the Developer ID Application identity and the team Apple ID for notarization. No custom provisioning profile or `notarytool` keychain profile should be needed.
- [ ] Configure GitHub Pages to publish from **GitHub Actions**; confirm the real project URL/capitalization/redirects match `https://brandonroehl.github.io/Put/appcast.xml`.
- [ ] Bootstrap the isolated feed branch if not already done and check out a `gh-pages` working copy at `../PutPages` (or pass `--pages-dir`):
  ```sh
  Scripts/bootstrap_gh_pages.sh --confirm
  git push origin gh-pages
  ```
- [ ] Restrict the GitHub `github-pages` environment used by the deploy-only Pages workflow. No release secrets or `release` environment are needed.
- [ ] Create reviewed release notes at `release-notes/<version>.md` (for example `release-notes/1.3.0.md`) when preparing a release.

## 2. Packaging and feed checks

- [ ] Run credential-free packaging dry run on a clean tree:
  ```sh
  Scripts/package-direct-release.sh --dry-run
  ```
  Expected: unsigned archive validates, `DRY RUN COMPLETE`, no ZIP/release artifact.
- [ ] Run a signed packaging rehearsal with an isolated rehearsal team/Xcode account and disposable Sparkle key into an isolated output dir. Verify Developer ID signature, Hardened Runtime, no `get-task-allow`, no App Sandbox, production APNs, CloudKit/iCloud container, embedded distribution profile, stapled ticket, Gatekeeper pass, byte length and SHA-256.
- [ ] Generate/verify a signed local feed with `Scripts/release-direct.sh` (or `Scripts/generate_signed_appcast.py`) using the disposable key in the login keychain matching the rehearsal app. Verify enclosure and feed signatures and preserved previous URLs.
- [ ] Exercise the actual pinned Sparkle client doing N→N+1 discovery from that local feed; verify quiet behavior/focus and that the offered version/build match the feed.
- [ ] Inspect finished Direct and MAS bundles independently:
  - Direct: Sparkle framework/helpers embedded, load command, `SUFeedURL`/`SUPublicEDKey`/security keys, Developer ID, Hardened Runtime, CloudKit/APNs.
  - MAS: **no** Sparkle linkage/framework/helpers/SU plist keys, no Updates tab/menu item/update check/notification prompt; sandbox on, clipboard fallback and CloudKit/APNs retained.
- [ ] Rehearse key rotation/restore from backup (see `docs/release-direct.md`), keeping production keys out of artifacts/logs.

## 3. Manual app behavior checks on a signed Direct build

### Menus and Settings
- [ ] Status item right-click shows `Check for Updates…` below About Put; overlay ellipsis shows the same menu and dismisses the overlay before presenting Sparkle.
- [ ] Hide the menu bar icon and verify the overlay ellipsis still provides the update action and overlay behavior stays intact.
- [ ] Manual check shows busy/disabled Checking…, then current/offline feedback; repeated clicks do not create duplicate updater windows.
- [ ] Offer state shows `Update to <display version>…`; only Sparkle-confirmed staged install shows `Restart to Update to <version>…`; clicking resumes the standard Sparkle UI/session.
- [ ] Settings → Updates shows installed marketing version + integer build, truthful status (never “up to date” before a successful check), localized last check or Never, same primary action, and View Release History opening `https://github.com/BrandonRoehl/Put/releases`.
- [ ] Keyboard navigation through all Settings tabs works; 520 × 420 minimum window remains usable/scrollable.
- [ ] Automatic checks default on daily; frequency options Hourly/Daily/Weekly/Monthly map to 3600/86400/604800/2592000; automatic download/install defaults off and can be opted into for normal quit without forced restart.
- [ ] Turning automatic checks off disables dependent controls, preserves chosen frequency, keeps manual checks usable, and leaves no effective automatic install.
- [ ] Changes made in Sparkle dialogs update the Updates tab live; reopening Settings does not create another updater.

### Notifications and quiet discovery
- [ ] First manual/interactive launch requests alert permission when undetermined; background/login startup does not prompt; first interactive reopen after login prompts only once.
- [ ] Denial leaves manual update actions usable and shows `Open Notification Settings…` (verify fallback button works); enabling notifications in System Settings is reflected on app activation and schedules the current offer.
- [ ] Scheduled eligible update sends one notification with “Put <version> is available” / “Click to review and install the update.”; user-initiated/manual checks do not notify.
- [ ] Automatic-install offer coalesces into one ready-to-restart notice when staged; no second banner for the same build across relaunch.
- [ ] Clicking notification opens the current update safely; stale click never installs an old build; no unwanted overlay toggle.
- [ ] Attention, Skip, Later, replacement/supersession, installation and opt-out remove only matching Put alerts; unrelated notifications remain.
- [ ] Opting out of notifications removes Put alerts while menus/Settings update actions still work.
- [ ] Foreground notification presentation behaves as intended (quiet, no focus theft) and no clipboard/profile data appears in requests.

## 4. Failure and distribution checks

- [ ] Exercise offline check, invalid/rotated signature, wrong feed bundle identity, incompatible minimum OS, missing archive, corrupt ZIP, and canceled/denied installer authorization; confirm the prior app remains usable.
- [ ] Exercise Skip vs Later, manual check rediscovering a skipped build, and no restart from stale cached state.
- [ ] Test Direct with Direct Paste disabled, denied Accessibility, and timeout: every commit still falls back to clipboard copy with correct toast; enabled/granted path still works.
- [ ] Run Put MAS with stale Direct preferences: no Direct update UI/notifications, sandbox preserved, MAS commit copies to clipboard for manual paste, CloudKit/APNs capability preserved.

## 5. Signed two-build upgrade rehearsal (#97) and release proof

- [ ] Build two increasing Developer ID signed, notarized, stapled rehearsal versions through the production-equivalent pipeline with isolated feed/keys. Record toolchain/tag/version/build/hashes/verified URLs.
- [ ] Install older app in a writable Applications location; seed disposable Registers, custom Register Bins, lock state and settings. Verify version/build and retained data before and after relaunch/upgrade.
- [ ] Verify manual menu actions from status item and overlay with icon hidden, Settings, release notes, skip and remind later.
- [ ] Verify quiet scheduled discovery at login, first interactive authorization, denial, one notification per build, actionable/stale clicks, foreground presentation, no focus theft.
- [ ] Exercise both normal-quit installation and voluntary restart, including installer authorization denial/cancellation.
- [ ] Exercise withdrawal, recovery after partial publication (public ZIP without feed), stale/concurrent promotion rejection, and a newer forward fix; record limitations of already cached offers.
- [ ] Run a real release with `Scripts/release-direct.sh` on an isolated rehearsal remote/feed (not production): verify packaging, appcast update, public asset re-download/length/SHA/signature, manual Pages deployment, live byte verification and `pages-state` recording.
- [ ] Document first-user bootstrap for older non-Sparkle Direct installs via verified manual download from Releases.
- [ ] Post **redacted** evidence in #97, distinguish rehearsal from live production deployment, leave any unavailable-credential/hardware checks explicit, then close #97 only when all required manual checks pass.

## 6. Production release (maintainer-controlled, after rehearsal passes)

- [ ] Review clean `main`, create stable increasing tag `vMAJOR.MINOR.PATCH` matching `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`, with reviewed `release-notes/<version>.md`.
- [ ] On the release Mac, run `Scripts/release-direct.sh` (default appcast checkout `../PutPages`), then manually publish the GitHub Release, verify the public ZIP against the signed feed, commit/push the `gh-pages` snapshot, dispatch `.github/workflows/pages.yml` with its `snapshot_commit`, and verify live Pages bytes and that no test feed/keys reached production.
- [ ] Support withdrawal via known-good signed snapshot/corrected feed without deleting ZIPs or lowering the high-water build; ship a higher build forward fix for installed users.
