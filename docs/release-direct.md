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
