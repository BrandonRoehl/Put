# Keep two builds and isolate Direct updates

The Copy-Only experiment in ADR-0001 added a third build to evaluate manual pasting, which users can already try by disabling Direct Paste. Retire that target and scheme while retaining the clipboard-only commit and fallback paths. Give the Direct build its own Sparkle capability independent of Direct Paste so that changing paste support cannot change who distributes updates.

## Consequences

- Both builds retain Hardened Runtime. Put uses Developer ID signing and notarization outside App Sandbox. Put MAS stays sandboxed and receives updates through the Mac App Store.
- Direct Paste still requires compile-time support, runtime enablement and Accessibility permission before posting keystrokes. Keep its disabled, unwired Settings row on MAS and preserve ADR-0007.
- Only Put links and embeds Sparkle. Exclude updater configuration, menu actions, Updates settings and update notification code from Put MAS. Runtime hiding alone would still ship the dependency.
- Debug may exercise Sparkle with an explicit test feed. Never point development builds at production by default.
