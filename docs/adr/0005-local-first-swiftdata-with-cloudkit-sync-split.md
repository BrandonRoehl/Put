# SwiftData local-first with an automatic CloudKit projection

Put's canonical data lives in a local SwiftData store with CloudKit disabled. A separate CloudKit-backed SwiftData projection contains only sync-eligible Clipboard History and custom Register Bins, their text/rich-text/link Registers, ownership, and the shared history capacity. Stable identities let `PutStore` project local changes and idempotently apply remote changes without content-based deduplication. Local-only Registers and every other app setting never enter the projection.

This preserves per-Register exclusion and safe enable/disable behavior while retaining automatic SwiftData/CloudKit transport and its standard merging. Put does not expose custom conflict prompts, Synchronize Now, or a last-successful-sync timestamp because automatic SwiftData does not provide those controls or that telemetry. The Sync UI is limited to the enable toggle and truthful account/container status.

## Considered Options

- **Single canonical store with automatic CloudKit sync**: rejected because individual local-only Registers cannot be excluded reliably, and toggling an existing local store into CloudKit does not provide the required preservation and initial-upload semantics.
- **Custom `CKSyncEngine` transport**: rejected for this version. It would provide custom conflict and transfer control, but the product chooses automatic merging and a smaller Sync UI instead.
- **Local canonical store plus automatic CloudKit projection (chosen)**: keeps local data independent of iCloud availability and makes sync eligibility explicit while retaining automatic transport.

## Consequences

- Clipboard History syncs along with custom Register Bins. Remote imports are matched only by stable identity, never collapsed by content.
- History capacity is the one synchronized setting. Eviction of a sync-eligible History Register propagates to other devices; eviction of a Local-only Register remains local to the device holding it.
- The storage spike (#14) validates projection lifecycle, initial upload, remote upsert, and store seams before the capture schema ticket (#3) begins.
- The local-only settings slice still shows a disabled Sync tab. The later sync ticket activates it and completes CloudKit integration; no custom conflict UI remains planned.
