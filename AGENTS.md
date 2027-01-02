# AGENTS.md

## Agent skills

### Issue tracker

Issues and specs for this repo live in GitHub Issues on `BrandonRoehl/Put`; use the `gh` CLI for all reads and writes. See `docs/agents/issue-tracker.md`.

### Triage labels

The tracker uses the five canonical labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` at the repo root and ADRs in `docs/adr/`. Read the glossary and every relevant ADR before exploring or planning work. If a change contradicts an ADR, surface it instead of silently overriding it. See `docs/agents/domain.md`.

### Implementation workflow

Ticket claiming, interim UI staging, verification commands, and completion requirements live in `docs/agents/implementation.md`. When starting work on a ticket, assign it to yourself with `gh issue edit <n> --add-assignee @me`.

### Code organization

Formatting, the 200-line split target, `TypeName+Concern.swift` naming, test splitting, and folder hierarchy live in `docs/agents/code-organization.md`. Read it before adding, moving, or splitting a Swift file, or running the formatter.
