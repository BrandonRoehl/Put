# Direct release tooling

This runbook covers packaging and publishing Direct builds per [ADR-0013](adr/0013-signed-direct-releases-on-github-pages.md) and the [Direct updates guide](features/direct-updates.md).

## Packaging a notarized Direct release (#93)

`Scripts/package-direct-release.sh` archives the **Put** scheme's Release configuration from a clean snapshot of `HEAD` (`git archive`), so gitignored `Config/Local.xcconfig` overrides and stale build output are never included. It requires:

- Xcode 27 toolchain and macOS 27 SDK.
- A clean working tree; the source revision is recorded with the artifact.
- Marketing version in `MAJOR.MINOR.PATCH` form (currently `1.0.0`) and a positive integer build.
- Bundle identifier `com.brandonroehl.Put`, team `V7JGZY6Z4Z`, minimum macOS `27.0`, and expected architectures (`PUT_ARCHS`, default `arm64`).

### Credential-free dry run

```sh
Scripts/package-direct-release.sh --dry-run
```

The dry run builds and archives unsigned Put Release into a private temporary directory, validates resolved build settings, Info.plist identity/version/minimum OS/architectures, and prints a clear `DRY RUN COMPLETE` summary. It never produces a releasable ZIP, signs, notarizes, requests credentials, or touches `--output-dir`.

### Signed pass

Required environment:

- `PUT_PROVISIONING_PROFILE_SPECIFIER`: Developer ID distribution profile supporting the app's existing CloudKit capabilities.
- `PUT_NOTARY_PROFILE`: `notarytool` keychain profile created with `xcrun notarytool store-credentials`.
- `PUT_SIGNING_IDENTITY` is expected to resolve from the login/CI keychain as `Developer ID Application`.
- For CI temporary keychains: `PUT_CERTIFICATE_P12`, `PUT_CERTIFICATE_PASSWORD`, and `PUT_KEYCHAIN_PASSWORD`. The script creates a private temporary keychain, imports the certificate, unlocks only for the run, and deletes the keychain and temporary files on every exit via a trap. Never echo these values, pass them on command lines in logs, or attach them to issues/artifacts.

```sh
Scripts/package-direct-release.sh --output-dir build/direct-release
```

The signed pass:
1. Archives and exports Developer ID Application with Hardened Runtime, timestamp and the distribution profile.
2. Rejects development signing, `get-task-allow`, App Sandbox drift, wrong identity/version/team/architecture/minimum OS, missing profile, non-production APNs, or missing CloudKit/iCloud container entitlements.
3. Verifies nested signatures/symlinks, submits a temporary `ditto` ZIP to `notarytool --wait`, requires `Accepted`, staples and validates `Put.app`, and only then creates `Put-<version>-<build>.zip` with `ditto -c -k --sequesterRsrc --keepParent`.
4. Extracts the final ZIP into a clean location and re-verifies top-level `Put.app`, codesign integrity, Gatekeeper assessment, staple ticket, identity, effective entitlements, shared plist content and embedded production profile.
5. Writes `<zip>.metadata` and prints the version, build, source SHA, toolchain/SDK, byte length and SHA-256. The ZIP is never stapled or re-signed after creation.

If any check fails, no releasable artifact is reported. Missing signing credentials, notarization acceptance, or real Gatekeeper assessment cannot be fabricated; record them as open manual/rehearsal checks until run on a Mac with the maintainer's distribution credentials (#97).

## Signed stable appcast (#94)

`Scripts/generate_signed_appcast.py` uses the pinned Sparkle 2.11.2 tools (`generate_appcast` and `sign_update`) to turn one final `Put-<version>-<build>.zip` plus reviewed Markdown into a verified signed feed candidate. It never deploys or touches Pages.

### One-time maintainer key setup

1. Locate the matching Sparkle tools under the resolved 2.11.2 artifact (`.../SourcePackages/artifacts/sparkle/Sparkle/bin`) or pass `--sparkle-tools`.
2. Create the production Ed25519 key once with the pinned `generate_keys --account <production-account>` (or pass an explicitly provisioned key file). Never generate a fresh production key per release.
3. Distribute the printed public key as `SUPublicEDKey` in the Direct Release config/artifact (replace the archive-rejected placeholder) and keep the private key in protected CI secrets with at least one independent encrypted backup. Rehearse restore and rotation separately. `generate_signed_appcast.py` accepts the key through the keychain account, `SPARKLE_ED_KEY_FILE`, or `SPARKLE_ED_KEY` stdin/file env without printing it; it refuses to generate keys itself.
4. Run from a clean checkout. The archive's embedded `SUPublicEDKey` is the trust anchor: a mismatched signing key fails enclosure and feed verification.

### Usage

```sh
SPARKLE_ED_KEY_FILE=/protected/path/ed-key \
python3 Scripts/generate_signed_appcast.py \
  --tag v0.0.1 --version 0.0.1 --build 1 \
  --zip Put-0.0.1-1.zip --notes Put-0.0.1-1.md \
  --existing-feed previous/appcast.xml \
  --output candidate/appcast.xml \
  --high-water-file candidate/history.json \
  --sparkle-tools ~/workspace/Sparkle/bin
```

Rules enforced offline:

- Strict stable `vMAJOR.MINOR.PATCH` tag matching the marketing version, with a positive increasing integer build above published, high-water and withdrawn builds. Reused or withdrawn builds are rejected.
- Final ZIP is top-level `Put.app` only with matching bundle ID, marketing version, build, actual minimum OS and required production Sparkle keys (`SUFeedURL`, `SUPublicEDKey`, `SUVerifyUpdateBeforeExtraction`, `SURequireSignedFeed`, `SURequireFeedBundleIdentifier`, no JavaScript). Enclosure must be a full `.zip` at the immutable absolute HTTPS GitHub Release URL, with exact length and Ed25519 signature verified against the embedded public key.
- Nonempty versioned Markdown whose basename matches the archive; the same text is embedded (escaped/CDATA) and verified; `<script`/`javascript:` are rejected.
- Existing appcast history is parsed strictly: malformed XML, deltas, beta/custom channels, duplicate builds and insecure URLs are rejected. Existing item blocks and original URLs are preserved while the new item is added; feed `sparkle:bundleIdentifier` is required.
- The final feed is re-signed after every transformation; its Sparkle signature block is verified against the embedded public key, content length, XML validity, URL constraints and old/new item preservation. No JavaScript or delta content is allowed.

The command only writes local candidate bytes and optional high-water JSON; publication is a separate trusted step (#95/#96). `generate_appcast`/`sign_update` use the pinned 2.11.2 client semantics; Sparkle verifies EdDSA feeds and updates against the embedded key (no expiring DSA key is used). Rotation requires publishing a new app build with the new public key (or Sparkle's documented key rotation flow) and rehearsing verification before withdrawing the old key. Expiry applies only to legacy DSA keys, not Ed25519.

Fixture verification performed: first release from empty history, second increasing release preserving original URLs, signed enclosure + feed verification against the test public key, and rejection of reused builds. Real pinned-client N→N+1 discovery and live deployment remain signed rehearsal checks (#97).

## GitHub Pages feed publishing (#95)

GitHub Pages must be configured to publish with **GitHub Actions** (not branch builds). Confirm the actual project HTTPS URL/capitalization/redirects against `SUFeedURL` (`https://brandonroehl.github.io/Put/appcast.xml`) before embedding it in a shipped app.

Bootstrap an isolated orphan `gh-pages` branch without copying source:

```sh
Scripts/bootstrap_gh_pages.sh --confirm
git push origin gh-pages
```

The bootstrap branch contains only a harmless `index.html` linking to GitHub Releases; it never advertises a fictitious update or a placeholder appcast.

`.github/workflows/pages.yml` accepts an explicit verified `gh-pages` snapshot commit, verifies that the snapshot directory contains only safe public resources (`appcast.xml` and/or bootstrap `index.html`, regular files, no JavaScript, signed HTTPS appcast), uploads that exact directory as the Pages artifact with no transformations, and deploys through the protected `github-pages` environment using `actions/deploy-pages`. Jobs use least-permission scopes (`pages: write` and `id-token: write` only in deployment), pinned action commits, and a non-canceling `pages-publish` concurrency lock. Content branch scripts are never executed; tooling comes from the trusted workflow revision.

After deployment, `Scripts/verify_live_feed.py` compares the live HTTPS bytes against the exact snapshot with bounded exponential retries for CDN delay; persistent mismatch fails visibly. The last verified deployment (`verified_sha256`, `snapshot_commit`, run id/time) is recorded on a separate orphan `pages-state` branch so it is tracked independently of `gh-pages` HEAD. Recover from a bad response by rerunning the workflow with the last known-good `snapshot_commit` from `pages-state` (or redeploying the previous gh-pages commit). A first-deployment upload failure or mismatch can be retried after fixing Pages/environment configuration; no snapshot is fabricated.

## Protected tagged release automation (#96)

`.github/workflows/release-direct.yml` runs for stable `vMAJOR.MINOR.PATCH` tag pushes (or explicit `workflow_dispatch` with `tag`), serialized with `concurrency: direct-release` and `cancel-in-progress: false`. Configure a protected GitHub **release** environment for signing/contents-write jobs and the **github-pages** environment for deployment; restrict them to authorized refs/tags. Required secrets live only in the protected release environment:

- `PUT_PROVISIONING_PROFILE_SPECIFIER`
- `PUT_NOTARY_PROFILE`
- `PUT_CERTIFICATE_P12_BASE64`, `PUT_CERTIFICATE_PASSWORD`, `PUT_KEYCHAIN_PASSWORD`
- `SPARKLE_ED_KEY` (piped to Sparkle tools via stdin/key file, never embedded in source or logs)

Release convention: reviewed notes live at `release-notes/<version>.md` (for example `release-notes/1.3.0.md`) with the same text used for GitHub Release notes and the signed embedded appcast notes. Create tags only on reviewed main commits; the workflow validates tag syntax, main ancestry, matching marketing version, stable notes, and increasing build against existing feed, tags and `release-state` high-water/withdrawn history before secrets are used.

Jobs are split for least privilege: `validate` (read), `build-test` (macOS 27 toolchain check, both Debug/Release schemes, full Put suite and Direct/MAS Sparkle-isolation inspection), `package` (protected `release` environment signs/notarizes and generates the verified candidate feed), `publish` (contents-write: draft release with final ZIP/metadata/feed, stable release publication, anonymous public asset re-download with length/SHA-256/signature verification before gh-pages fast-forward promotion using expected prior revision, and `release-state` history update), then reusable `pages.yml` deployment. Ordinary duplicate runs fail if a release already exists.

Recovery: dispatch the workflow with `recover: true` and the existing tag. It never rebuilds/replaces immutable release assets; it re-verifies the existing public ZIP/metadata/feed signature/length/SHA-256 and resumes only a missing feed promotion (or no-ops when the build is already live). Withdrawal: deploy a known-good previous signed snapshot, or generate and publish a corrected feed without deleting ZIPs or reducing the high-water mark; already installed copies require a forward higher-build release. A failed promotion may leave the public Release without a feed entry; rerun recovery after fixing the issue.

Rehearsals must use isolated keys/feeds/environments and never attach secrets. Missing macOS 27 runner provisioning, signing/notarization credentials, protected Pages settings, and real signed upgrade evidence remain open until exercised on maintainer infrastructure (#97).
