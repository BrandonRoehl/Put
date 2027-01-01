# Direct release tooling

This runbook covers packaging and publishing Direct builds per [ADR-0013](adr/0013-signed-direct-releases-on-github-pages.md), [ADR-0014](adr/0014-manual-on-device-direct-releases.md) and the [Direct updates guide](features/direct-updates.md). Releases are built, signed and notarized manually on the maintainer's Mac using Xcode's existing Accounts and signing, plus the Sparkle private key stored in the login keychain.

## Packaging a notarized Direct release (#93)

`Scripts/package-direct-release.sh` archives the **Put** scheme's Release configuration from a clean snapshot of `HEAD` (`git archive`), so gitignored `Config/Local.xcconfig` overrides and stale build output are never included. It requires:

- Xcode 27 toolchain and macOS 27 SDK.
- A clean working tree; the source revision is recorded with the artifact.
- Marketing version in `MAJOR.MINOR.PATCH` form and a positive integer build.
- Bundle identifier `com.brandonroehl.Put`, team `V7JGZY6Z4Z`, minimum macOS `27.0`, and expected architectures (`PUT_ARCHS`, default `arm64`).
- A Developer ID Application identity and Apple ID account configured in Xcode Accounts on this Mac for signing and notarization.

### Credential-free dry run

```sh
Scripts/package-direct-release.sh --dry-run
```

The dry run builds and archives unsigned Put Release into a private temporary directory, validates resolved build settings, Info.plist identity/version/minimum OS/architectures, and prints a clear `DRY RUN COMPLETE` summary. It never produces a releasable ZIP, signs, notarizes, requests credentials, or touches `--output-dir`.

### Signed pass

No provisioning-profile, certificate, keychain-password, or notary-profile environment variables are required. Configure the Developer ID Application signing identity and the team's Apple ID in Xcode Accounts on the device before running:

```sh
Scripts/package-direct-release.sh --output-dir build/direct-release
```

The signed pass:
1. Archives Put Release with the project's automatic signing and exports Developer ID Application with `destination=upload`, which sends the archive to Apple's notarization service through the configured Xcode account.
2. Waits for `xcodebuild -exportNotarizedApp` to export the accepted, stapled app (polling for up to `PUT_NOTARY_TIMEOUT` seconds, default 3600).
3. Rejects development signing, `get-task-allow`, App Sandbox drift, wrong identity/version/team/architecture/minimum OS, missing embedded distribution profile, non-production APNs, or missing CloudKit/iCloud container entitlements.
4. Verifies nested signatures/symlinks, validates the staple, and only then creates `Put-<version>-<build>.zip` with `ditto -c -k --sequesterRsrc --keepParent`.
5. Extracts the final ZIP into a clean location and re-verifies top-level `Put.app`, codesign integrity, Gatekeeper assessment, staple ticket, identity, effective entitlements, shared plist content and embedded production profile.
6. Writes `<zip>.metadata` and prints the version, build, source SHA, toolchain/SDK, byte length and SHA-256. The ZIP is never stapled or re-signed after creation.

If any check fails, no releasable artifact is reported. Missing Xcode account/signing configuration or real notarization acceptance cannot be fabricated; record them as open manual/rehearsal checks until run on a Mac with the maintainer's credentials (#97).

## One-command release and appcast update

`Scripts/release-direct.sh` packages the Direct build, signs and notarizes it with the same Xcode account flow, generates the signed Sparkle appcast with the key from the login keychain, and updates `appcast.xml` in the `gh-pages` checkout. Its default Pages directory is `../PutPages` relative to this repository; override it with `--pages-dir`.

Prerequisites:
- A clean checkout, reviewed release notes at `release-notes/<version>.md`, and `Config/Put.xcconfig` containing the intended marketing version and increasing integer build.
- The Xcode account/signing/notarization setup from the packaging section.
- The production Sparkle Ed25519 key in the login keychain under account `ed25519` (override with `SPARKLE_ED_ACCOUNT`).
- A `gh-pages` working copy at `../PutPages` (or pass `--pages-dir`); it may start with only the bootstrap `index.html`.

```sh
Scripts/release-direct.sh
```

Options: `--pages-dir <dir>`, `--output-dir <dir>`, `--notes <path>`, `--tag <vMAJOR.MINOR.PATCH>`, `--sparkle-tools <dir>`, `--high-water-file <path>`, `--withdrawn-builds <csv>`, and `--dry-run` (delegates to the package dry run and stops). The script reads the version/build from `Config/Put.xcconfig`, writes artifacts to `build/direct-release` by default, resolves the pinned Sparkle tools if needed, and atomically installs the verified `appcast.xml` only after all feed/enclosure checks pass.

`Scripts/release-direct.sh` does not create the GitHub Release, commit or push `gh-pages`, or deploy Pages. After it succeeds, complete the manual publish steps below.

## Manual publish steps

1. Create the stable GitHub Release for the tag and upload the ZIP, metadata and appcast (the release notes can be the reviewed Markdown file):
   ```sh
   VERSION="0.0.1" BUILD="1" \
   gh release create "v${VERSION}" \
     "build/direct-release/Put-${VERSION}-${BUILD}.zip" \
     "build/direct-release/Put-${VERSION}-${BUILD}.zip.metadata" \
     "../PutPages/appcast.xml" \
     --title "Put ${VERSION}" --notes-file "release-notes/${VERSION}.md"
   ```
2. Verify the public asset against the signed feed before promoting the feed:
   ```sh
   VERSION="0.0.1" BUILD="1" \
   curl -fL -o /tmp/Put-${VERSION}-${BUILD}.zip \
     "https://github.com/BrandonRoehl/Put/releases/download/v${VERSION}/Put-${VERSION}-${BUILD}.zip"
   public_key="$(awk -F= '$1=="public_key" {print $2}' "build/direct-release/Put-<version>-<build>.zip.metadata")"
   python3 Scripts/verify_public_asset.py \
     --appcast ../PutPages/appcast.xml --zip /tmp/Put-${VERSION}-${BUILD}.zip \
     --build "<build>" --public-key "$public_key"
   ```
3. Commit and push the updated feed in the `gh-pages` checkout:
   ```sh
   git -C ../PutPages add appcast.xml
   git -C ../PutPages commit -m "Publish Put <version> build <build>"
   git -C ../PutPages push origin gh-pages
   ```
4. Deploy the exact verified snapshot through the deploy-only Pages workflow:
   ```sh
   snapshot_commit="$(git -C ../PutPages rev-parse HEAD)"
   gh workflow run pages.yml -f snapshot_commit="$snapshot_commit"
   ```
   `.github/workflows/pages.yml` verifies the snapshot contains only safe public resources, uploads that exact directory, deploys through the `github-pages` environment, verifies the live HTTPS bytes, and records the deployment on `pages-state`.

Withdrawal and recovery remain manual: redeploy a known-good `gh-pages` snapshot commit through `pages.yml`, or generate and publish a corrected signed feed without deleting ZIPs or lowering the high-water build. Already installed copies require a forward higher-build release.

## Signed stable appcast (#94)

`Scripts/generate_signed_appcast.py` uses the pinned Sparkle 2.11.2 tools (`generate_appcast` and `sign_update`) to turn one final `Put-<version>-<build>.zip` plus reviewed Markdown into a verified signed feed candidate. It never deploys or touches Pages.

### One-time maintainer key setup

1. Locate the matching Sparkle tools under the resolved 2.11.2 artifact (`.../SourcePackages/artifacts/sparkle/Sparkle/bin`) or pass `--sparkle-tools`.
2. Create the production Ed25519 key once with the pinned `generate_keys --account ed25519` and keep it in the login keychain. Never generate a fresh production key per release. Back up the key independently and rehearse restore and rotation separately.
3. Place the printed public key in `SPARKLE_PUBLIC_ED_KEY[config=Release]` in `Config/Put.xcconfig`; `SUPublicEDKey` in the Direct Release artifact is generated from that setting. Keep the private key only in the login keychain. `generate_signed_appcast.py` reads the key through the Sparkle keychain account (`ed25519` by default, `SPARKLE_ED_ACCOUNT` to override) and refuses to generate keys itself.
4. Run from a clean checkout. The archive's embedded `SUPublicEDKey` is the trust anchor: a mismatched signing key fails enclosure and feed verification.

### Usage

```sh
python3 Scripts/generate_signed_appcast.py \
  --tag v0.0.1 --version 0.0.1 --build 1 \
  --zip Put-0.0.1-1.zip --notes release-notes/0.0.1.md \
  --existing-feed previous/appcast.xml \
  --output candidate/appcast.xml \
  --high-water-file candidate/history.json \
  --sparkle-tools ~/workspace/Sparkle/bin
```

Rules enforced offline:

- Strict stable `vMAJOR.MINOR.PATCH` tag matching the marketing version, with a positive increasing integer build above published, high-water and withdrawn builds. Reused or withdrawn builds are rejected.
- Final ZIP is top-level `Put.app` only with matching bundle ID, marketing version, build, actual minimum OS and required production Sparkle keys (`SUFeedURL`, `SUPublicEDKey`, `SUVerifyUpdateBeforeExtraction`, `SURequireSignedFeed`, `SURequireFeedBundleIdentifier`, no JavaScript). Enclosure must be a full `.zip` at the immutable absolute HTTPS GitHub Release URL, with exact length and Ed25519 signature verified against the embedded public key.
- Nonempty versioned Markdown whose filename matches the version or archive basename; the same text is embedded (escaped/CDATA) and verified; `<script`/`javascript:` are rejected.
- Existing appcast history is parsed strictly: malformed XML, deltas, beta/custom channels, duplicate builds and insecure URLs are rejected. Existing item blocks and original URLs are preserved while the new item is added; feed `sparkle:bundleIdentifier` is required.
- The final feed is re-signed after every transformation; its Sparkle signature block is verified against the embedded public key, content length, XML validity, URL constraints and old/new item preservation. No JavaScript or delta content is allowed.

The command only writes local candidate bytes and optional high-water JSON; `Scripts/release-direct.sh` installs the candidate into the `gh-pages` checkout. `generate_appcast`/`sign_update` use the pinned 2.11.2 client semantics; Sparkle verifies EdDSA feeds and updates against the embedded key (no expiring DSA key is used). Rotation requires publishing a new app build with the new public key (or Sparkle's documented key rotation flow) and rehearsing verification before withdrawing the old key. Expiry applies only to legacy DSA keys, not Ed25519.

## GitHub Pages feed publishing (#95)

GitHub Pages must be configured to publish with **GitHub Actions** (not branch builds). Confirm the actual project HTTPS URL/capitalization/redirects against `SUFeedURL` (`https://brandonroehl.github.io/Put/appcast.xml`) before embedding it in a shipped app.

Bootstrap an isolated orphan `gh-pages` branch without copying source (or use the existing `../PutPages` checkout):

```sh
Scripts/bootstrap_gh_pages.sh --confirm
git push origin gh-pages
```

The bootstrap branch contains only a harmless `index.html` linking to GitHub Releases; it never advertises a fictitious update or a placeholder appcast. The `gh-pages` working copy holds only `appcast.xml` and/or `index.html`; the release script updates `appcast.xml` there.

`.github/workflows/pages.yml` is the deploy-only workflow. It accepts an explicit verified `gh-pages` snapshot commit, verifies that the snapshot directory contains only safe public resources (`appcast.xml` and/or bootstrap `index.html`, regular files, no JavaScript, signed HTTPS appcast), uploads that exact directory as the Pages artifact with no transformations, and deploys through the `github-pages` environment using `actions/deploy-pages`. Jobs use least-permission scopes (`pages: write` and `id-token: write` only in deployment), pinned action commits, and a non-canceling `pages-publish` concurrency lock. Content branch scripts are never executed; tooling comes from the trusted workflow revision.

After deployment, `Scripts/verify_live_feed.py` compares the live HTTPS bytes against the exact snapshot with bounded exponential retries for CDN delay; persistent mismatch fails visibly. The last verified deployment (`verified_sha256`, `snapshot_commit`, run id/time) is recorded on a separate orphan `pages-state` branch so it is tracked independently of `gh-pages` HEAD. Recover from a bad response by rerunning the workflow with the last known-good `snapshot_commit` from `pages-state` (or redeploying the previous gh-pages commit). A first-deployment upload failure or mismatch can be retried after fixing Pages/environment configuration; no snapshot is fabricated.

## Manual release policy

Per [ADR-0014](adr/0014-manual-on-device-direct-releases.md), `.github/workflows/release-direct.yml` is removed: GitHub does not build, sign, package, publish or recover releases, and no release environment secrets are required. Releases are cut manually on the device with `Scripts/release-direct.sh`. Keep tags on reviewed main commits, bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`, and add `release-notes/<version>.md`; the release script and generator enforce matching versions, increasing builds, reviewed notes and existing feed history. Rehearse with isolated keys/feeds before production; never attach secrets to issues or artifacts.
