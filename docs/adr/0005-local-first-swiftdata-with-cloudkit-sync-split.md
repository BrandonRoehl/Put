# SwiftData local-first, with CloudKit sync split across tickets

Put stores data in SwiftData and ships local-only first. Models are shaped for CloudKit from day one (every synced attribute optional or defaulted, optional relationships, no unique constraints) so a later ticket can enable CloudKit private-database sync without a schema migration. The first ticket renders the Sync tab with the Enable iCloud Sync row greyed out and unwired; the sync ticket wires entitlements, the toggle, last-sync status, Synchronize Now, and conflict resolution.

## Considered Options

- CloudKit wired in the first store ticket: larger first slice, includes CloudKit container setup and entitlements.
- Local-only first with CloudKit-compatible models and a greyed Sync row (chosen): lets the core capture/Putboard experience land first while keeping the full Sync design visible.
