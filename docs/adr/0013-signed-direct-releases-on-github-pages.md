# Publish a signed stable feed on GitHub Pages

> Superseded in part by [ADR-0014](0014-manual-on-device-direct-releases.md): releases are built, signed and notarized manually on the maintainer's device instead of a tag-triggered GitHub Actions workflow. The immutable GitHub Release and signed Pages feed invariants below still apply.

Existing installations depend on a durable feed URL and signing identity. Publish immutable, versioned ZIPs through GitHub Releases and serve the signed appcast at the verified HTTPS project Pages URL, expected to be https://brandonroehl.github.io/Put/appcast.xml. Keep the deployable feed history on gh-pages and explicitly deploy the validated snapshot with GitHub Actions because workflow token pushes alone do not trigger branch-based Pages builds.

## Consequences

- Trigger on stable vMAJOR.MINOR.PATCH tags. Match the project's marketing version and require a separately maintained increasing integer build. Use the build for ordering and the marketing version for display. Require versioned human-written Markdown for both release surfaces.
- Use a protected release environment. Sign the Direct app with Developer ID, notarize, staple, validate, then package Put.app preserving symlinks. Sign the exact final ZIP and the feed with Sparkle's tools. Require verification before extraction, signed metadata and feed binding to the shipping bundle identifier. Embed release notes in the signed feed. Keep private keys out of source, logs and published artifacts. Back up and rehearse recovery before release.
- Serialize publication and reject stale versions or asset collisions. Verify the public ZIP against the signed candidate before promoting the feed. Deploy the exact validated bytes without site transformations and verify the live result. Retain the last good snapshot for recovery. A failed promotion may leave a public release without a feed entry.
- Withdraw a defective entry by redeploying a known-good signed snapshot or publishing a corrected signed feed. Preserve published archives and the build high-water mark. Already installed copies require a forward fix. No beta channels, staged rollout, delta archives or MAS submission.

See [Sparkle publishing](https://sparkle-project.org/documentation/publishing/), [validation settings](https://sparkle-project.org/documentation/customization/) and [GitHub Pages deployment](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site).
