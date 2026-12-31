# Implementation workflow

## Starting a ticket

1. Read the ticket's parent spec, original spec #1, the ticket, its comments, and every referenced feature/ADR document. For [#87](https://github.com/BrandonRoehl/Put/issues/87) and its sub-issues, follow [Direct updates](../features/direct-updates.md) where it supersedes #1.
2. Read `GLOSSARY.md` and every ADR in `docs/adr/` that touches the area you are changing.
3. For Register loading, capture, commit, Direct Paste, file preparation, Sync, polling, or lazy-layout work, read `docs/agents/concurrency-and-loading.md`. Every changed asynchronous operation needs explicit executor ownership, cancellation behavior, and deterministic stale-work tests.
4. Confirm the native blocker count is zero with `gh api repos/BrandonRoehl/Put/issues/<n> --jq .issue_dependencies_summary.blocked_by`.
5. Assign the ticket to yourself with `gh issue edit <n> --add-assignee @me` when the user has asked for implementation.
6. Keep the ticket's acceptance criteria and issue dependencies current. Do not start downstream work on the basis of titles alone.

## Interim UI staging

- #2 shows Preferences… disabled until #10 enables it. About, Help, Quit, and the overlay ellipsis work in #2.
- The overlay `+` control arrives with #6 and search arrives with #7; earlier tickets hide them.
- No ticket ships a clickable no-op control. Later-ticket controls are hidden or explicitly disabled as stated in the ticket.
- Put Help opens `https://github.com/BrandonRoehl/Put#readme`.

## Storage sequencing

#14 validates the canonical-local-store/automatic-CloudKit-projection architecture before #3 establishes the capture schema. Do not start #3 until #14 is closed and any resulting ADR/spec changes are reflected in #3.

## Verification

After #2 establishes the schemes and test target, run the relevant commands from the repository root:

```sh
xcodebuild -project Put.xcodeproj -scheme Put -configuration Debug -destination 'platform=macOS' build
xcodebuild -project Put.xcodeproj -scheme 'Put MAS' -configuration Debug -destination 'platform=macOS' build
xcodebuild -project Put.xcodeproj -scheme Put -configuration Debug -destination 'platform=macOS' test
```

Inspect each finished bundle's processed `Info.plist`, executable load commands, embedded frameworks and helper services. Only the Direct build may contain Sparkle linkage, Sparkle resources or SU updater keys; Put MAS must remain free of them.

For any work named in step 3, complete the applicable deterministic race, cancellation, executor, and bounded-work checks in `docs/agents/concurrency-and-loading.md`. Use large fixtures to prove bounded fetch shape and memory/work through observable counts; wall-clock timing alone does not satisfy verification.

Also perform the ticket's manual macOS checks that cannot be covered by unit tests, including overlay focus/dismissal, global-hotkey scope, Accessibility, login launch, pasteboard privacy, and real iCloud behavior as applicable. For concurrency and loading changes, include the relevant fast-scroll, overlapping-commit, Direct Paste dismissal/reopening, large-capture, missing-file, and Sync-burst scenarios. Use the Xcode MCP for builds/tests when available; open the workspace first for approval.

## Completing a ticket

- Every acceptance checkbox must be satisfied and checked.
- Comment on the issue with the verification performed and any manual steps or limitations.
- Close the issue only after the relevant builds/tests and required manual checks pass.
- Do not treat PRs as a triage/request surface; GitHub Issues remain the source of truth.
