# Run Direct releases manually on a signed device

Developer ID signing and notarization are configured in Xcode on the maintainer's Mac, and the Sparkle Ed25519 private key lives in the login keychain. Running Direct release builds in GitHub Actions would duplicate those credentials as repository secrets and depend on a compatible hosted macOS runner. Build, sign, notarize and update the feed on the maintainer's Mac using Xcode automatic signing, Xcode Accounts notarization, and the keychain Sparkle key. This supersedes the tag-triggered release workflow and protected release-environment secrets of ADR-0013 while retaining its immutable release and signed Pages feed contract.

## Consequences

- `Scripts/release-direct.sh` packages the Direct build, signs it with Xcode automatic signing, notarizes it through the configured Xcode account, and updates the signed appcast in the `gh-pages` checkout at `../PutPages` by default (override with `--pages-dir`). `Scripts/package-direct-release.sh` remains usable alone.
- No GitHub workflow builds, tests, signs, packages, publishes releases, or stores signing, notarization, provisioning, or Sparkle credentials. The deploy-only Pages workflow remains for explicitly deploying a verified `gh-pages` snapshot.
- Maintain ADR-0013's feed invariants: immutable versioned ZIPs on GitHub Releases, increasing integer builds, signed feed and enclosure binding, embedded release notes, private-key secrecy, and build high-water preservation. Publishing the GitHub Release, committing/pushing the Pages snapshot, deploying Pages and verifying live bytes remain explicit maintainer steps.
- Xcode Accounts, Developer ID signing and the Sparkle keychain key are device-local prerequisites. Back up keys and rehearse recovery outside the repository.
