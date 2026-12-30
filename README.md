# Put

Put is a macOS menu-bar clipboard history and Putboard app. It captures full pasteboard snapshots as Registers, organizes them into Putboards, and restores rich or plain content through a keyboard-first overlay.

## Documentation

- [Product vocabulary](GLOSSARY.md)
- [Feature specifications](docs/features/)
- [Architecture decisions](docs/adr/)
- [Agent workflow](AGENTS.md)
- [GitHub issues and implementation tickets](https://github.com/BrandonRoehl/Put/issues)

## Shortcuts and Siri

Put includes App Intents and App Shortcuts for Shortcuts.app and Siri:

- **Open Put** — opens the Putboard overlay. Example phrase: “Open Put”.
- **Get Latest Register** — returns the newest accessible Register, optionally
  filtered by kind (Any, Text, Rich Text, Link, Image, Files) or Putboard.
  Example phrase: “Get latest register from Put”.
- **Search Registers** — searches accessible Registers by query, optionally
  filtered by Putboard, kind, and a bounded limit. Example Shortcut step:
  search for “Safari” links across selected Putboards.
- **Create Text Register** — creates a plain-text Register in a chosen Putboard
  or Clipboard History by default. Example Shortcut step: create a text Register
  from the current Shortcut input and target “Work”.
- **Create Link Register** — creates a link Register from an absolute URL in a
  chosen Putboard or Clipboard History by default. Example Shortcut step: create
  a link Register from a shared URL into “Reading”.
- **Move Register to Putboard** — moves an accessible Register to an accessible
  Putboard, refreshing its entry time while preserving its capture time.
  Example Shortcut step: chain **Get Latest Register** into **Move Register to
  Putboard** and choose a Putboard such as “Work”.

Putboard and Register entities appear in Shortcuts.app. Locked Putboards are
excluded from Putboard pickers and queries, rejected as requested targets, and
cannot be unlocked from Shortcuts or Siri; unlock them in Put's overlay. See
[docs/features/app-intents.md](docs/features/app-intents.md) for behavior,
ordering/error rules, and manual Shortcuts.app and Siri verification steps.

## Building

Put is a macOS-only menu-bar agent built with three schemes: `Put` (Direct), `Put Copy-Only`, and `Put MAS` (Mac App Store). See [docs/agents/implementation.md](docs/agents/implementation.md) for verification commands and `Config/Local.xcconfig.example` for local bundle identifier and team overrides.
