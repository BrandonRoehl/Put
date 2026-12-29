# Put

Put is a macOS menu-bar clipboard history and Putboard app. It captures full pasteboard snapshots as Registers, organizes them into Putboards, and restores rich or plain content through a keyboard-first overlay.

## Documentation

- [Product vocabulary](GLOSSARY.md)
- [Feature specifications](docs/features/)
- [Architecture decisions](docs/adr/)
- [Agent workflow](AGENTS.md)
- [GitHub issues and implementation tickets](https://github.com/BrandonRoehl/Put/issues)

## Building

Put is a macOS-only menu-bar agent built with three schemes: `Put` (Direct), `Put Copy-Only`, and `Put MAS` (Mac App Store). See [docs/agents/implementation.md](docs/agents/implementation.md) for verification commands and `Config/Local.xcconfig.example` for local bundle identifier and team overrides.
