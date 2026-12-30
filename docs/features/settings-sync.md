# Settings — Sync

## UI

- **Enable iCloud Sync** checkbox, default OFF.
- Automatic status/error text limited to states Put can report truthfully: Off, On, iCloud unavailable, or CloudKit container/setup failure.
- There is no **Synchronize Now** button, **Last sync** timestamp, transfer-progress indicator, or custom conflict prompt. Automatic SwiftData/CloudKit does not expose honest controls or telemetry for them.

## What syncs

- Clipboard History and custom Register Bins, including custom Register Bin name, color, and order and the built-in identity of Clipboard History.
- Registers of kind text, rich text without embedded attachments, and link, including their owning Register Bin membership and Register Bin entry/capture timestamps.
- **History capacity** is the one synchronized app setting. Capacity changes and eviction of sync-eligible History Registers apply across devices.
- Not synced (device-local): every other General, Shortcuts, Rules, and MCP setting; Register Bin lock state; all image/file/directory Registers; file references; rich text with embedded attachments; missing-reference state. Local-only Registers are absent on other devices and their Register Bin membership stays local (see ADR-0004).
- Locking a Register Bin is a local UI privacy lock only. The locked UUID list is device-local and never enters the CloudKit projection, and locking/unlocking changes no canonical Register Bin snapshot or projection field. Sync-eligible Registers in a locked Register Bin still sync to the user's other devices when iCloud Sync is enabled; disabling sync or keeping sensitive items Local-only is required for cross-device privacy. Locked Register Bins are excluded from Put's read surfaces while locked, and non-overlay surfaces never have an overlay session unlock.
- Evicting or clearing a sync-eligible History Register propagates deletion. Evicting or clearing a Local-only Register affects only the device where it exists; Local-only Registers on other devices remain.

## Architecture and merging

- The canonical SwiftData store is always local with CloudKit disabled. A separate CloudKit-backed SwiftData projection contains only sync-eligible records and the shared history capacity.
- Stable identities let `PutStore` project local changes and idempotently upsert remote changes. Remote imports never run capture rules or content deduplication.
- Duplicate coalescing remains limited to a new local capture exactly matching the newest Register currently in Clipboard History. There is no global or cross-device content deduplication.
- Models are CloudKit-compatible from the start (optional/defaulted attributes, optional relationships where used, no unique constraints). Ownership between canonical and projected records uses stable identity rather than a cross-store SwiftData relationship.
- Standard automatic SwiftData/CloudKit merging is the only conflict behavior. Put does not present Keep iCloud / Keep Local choices.
- The storage spike (#14) validates this topology before capture schema work begins in #3.

## Toggle behavior

- Enabling creates or reloads the CloudKit projection and uploads all existing sync-eligible local Register Bins, Registers, and history capacity.
- Disabling stops CloudKit transport while keeping all canonical local data. Local changes continue to be recorded for projection the next time sync is enabled.
- If iCloud is unavailable or signed out during setup, revert the toggle to OFF and show the inline unavailable state. Canonical local data is unaffected.
- Sync runs in Direct, Copy-Only, and Mac App Store builds; CloudKit entitlements/container are validated by the spike and completed in the sync ticket.
- Toggling applies immediately to the projection and refreshes the UI without replacing or discarding the canonical local store.

## Implementation state

- The Sync tab has an active Enable iCloud Sync checkbox (default OFF) and automatic status text limited to Off, On, iCloud unavailable, or CloudKit container/setup failure.
- The toggle persists device-locally; only history capacity is projected.
- CloudKit entitlements/container are configured for Direct, Copy-Only, and Mac App Store builds; enrolled provisioning and real two-Mac verification remain human manual steps documented in `docs/spikes/cloudkit-projection-spike.md`.
- Before each projection upload, a device-local baseline reconciles remote projection additions/updates/deletions into canonical storage without replacing canonical or local-only data. Canonical local changes refresh the projection on mutations, and refresh runs when the app becomes active or the Sync tab opens.
