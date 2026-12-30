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
  filtered by Putboard, kind, and a bounded limit.
- **Create Text Register** — creates a plain-text Register in a chosen Putboard
  or Clipboard History by default.
- **Create Link Register** — creates a link Register from an absolute URL in a
  chosen Putboard or Clipboard History by default.

Putboard and Register entities appear in Shortcuts.app, and locked Putboards are
excluded from queries and rejected as requested targets. See
[docs/features/app-intents.md](docs/features/app-intents.md) for behavior,
ordering/error rules, and manual Shortcuts.app and Siri verification steps.

## Building

Put is a macOS-only menu-bar agent built with three schemes: `Put` (Direct), `Put Copy-Only`, and `Put MAS` (Mac App Store). See [docs/agents/implementation.md](docs/agents/implementation.md) for verification commands and `Config/Local.xcconfig.example` for local bundle identifier and team overrides.
