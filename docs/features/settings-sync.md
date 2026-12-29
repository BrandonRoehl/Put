# Settings — Sync

## UI

- **Enable iCloud Sync** checkbox, default OFF.
- Status line "Last sync: …" using relative formatting (or "Never" before the first sync).
- **Synchronize Now** button: disabled when sync is off or a sync is in progress; triggers an immediate sync attempt when enabled.
- Inline status/error text for unavailable iCloud account, failures, or in-progress state.
- Help `?` button bottom-right opens an inline explanation popover.

## What syncs

- Putboards: name, color, and order (Clipboard History is built-in).
- Registers of kind text, rich text without embedded attachments, and link, including their owning Putboard membership.
- Not synced (device-local): General, Shortcuts, and Rules settings; all image/files Registers; file references; rich text with embedded attachments; missing-reference state. These are absent on other devices and their Putboard membership stays local (see ADR-0004).
- Sync uses SwiftData + CloudKit private database; models are CloudKit-compatible from the start (optional/defaulted attributes, optional relationships, no unique constraints; ADR-0005).

## Toggle behavior

- Toggling applies immediately: the SwiftData container reloads and UI refreshes.
- Enabling uploads all existing sync-eligible local Registers and Putboards.
- Disabling stops syncing while keeping all local data.
- If iCloud is unavailable or signed out, revert the toggle to OFF and show an inline error.
- Sync runs in both Direct and Mac App Store builds; CloudKit entitlements/container are wired in the sync ticket.
- Last sync updates after successful sync; failures leave last-sync timestamp and show inline status.

## Conflicts

- Standard SwiftData/CloudKit merging is attempted first.
- When conflicts cannot be automatically merged, show one non-dismissible app-modal prompt for the current conflict batch stating how many Registers/Putboards conflict and asking **Keep iCloud** vs **Keep Local**.
- The prompt has no close button; Esc does nothing; overlay dismissal and in-app Quit are blocked until a choice is made. (Force-quit via system remains out of our control.)
- The choice applies to every conflict in that batch: Keep iCloud replaces the conflicting local copies with iCloud versions; Keep Local overwrites the conflicting iCloud copies with local versions. Sync resumes afterward.

## Ticket-A state (local-only slice)

- Sync tab is visible with the Enable iCloud Sync row greyed out, disabled, and unwired, plus caption "iCloud Sync is not available in this build".
- Last sync / Synchronize Now shown disabled or omitted consistently with the greyed row.
- The sync ticket makes the toggle active and wires CloudKit, entitlements, conflict handling, and last-sync status.
