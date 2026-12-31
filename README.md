# Put

Put is a macOS menu-bar clipboard history and Register Bin app. It captures full pasteboard snapshots as Registers, organizes them into Register Bins, and restores rich or plain content through a keyboard-first overlay.

## Documentation

- [Product vocabulary](GLOSSARY.md)
- [Feature specifications](docs/features/)
- [Architecture decisions](docs/adr/)
- [Agent workflow](AGENTS.md)
- [GitHub issues and implementation tickets](https://github.com/BrandonRoehl/Put/issues)

## Shortcuts and Siri

Put includes App Intents and App Shortcuts for Shortcuts.app and Siri:

- **Open Put** — opens the Register Bin overlay. Example phrase: “Open Put”.
- **Get Latest Register** — returns the newest accessible Register, optionally
  filtered by kind (Any, Text, Rich Text, Link, Image, Files) or Register Bin.
  Example phrase: “Get latest register from Put”.
- **Search Registers** — searches accessible Registers by query, optionally
  filtered by Register Bin, kind, and a bounded limit. Example Shortcut step:
  search for “Safari” links across selected Register Bins.
- **Create Text Register** — creates a plain-text Register in a chosen Register Bin
  or Clipboard History by default. Example Shortcut step: create a text Register
  from the current Shortcut input and target “Work”.
- **Create Link Register** — creates a link Register from an absolute URL in a
  chosen Register Bin or Clipboard History by default. Example Shortcut step: create
  a link Register from a shared URL into “Reading”.
- **Move Register to Bin** — moves an accessible Register to an accessible
  Register Bin, refreshing its entry time while preserving its capture time.
  Example Shortcut step: chain **Get Latest Register** into **Move Register to
  Bin** and choose a Register Bin such as “Work”.

Register Bin and Register entities appear in Shortcuts.app. Locked Register Bins are
excluded from Register Bin pickers and queries, rejected as requested targets, and
cannot be unlocked from Shortcuts or Siri; unlock them in Put's overlay. See
[docs/features/app-intents.md](docs/features/app-intents.md) for behavior,
ordering/error rules, and manual Shortcuts.app and Siri verification steps.

## Building

Put is a macOS-only menu-bar agent built with two schemes: `Put` (Direct) and `Put MAS` (Mac App Store). See [docs/features/builds-and-distribution.md](docs/features/builds-and-distribution.md), [Direct updates](docs/features/direct-updates.md) and [spec #87](https://github.com/BrandonRoehl/Put/issues/87) for the two-build matrix and manual on-device release tooling. Verification commands live in [docs/agents/implementation.md](docs/agents/implementation.md), and [Config/Local.xcconfig.example](Config/Local.xcconfig.example) documents local bundle identifier and team overrides.
