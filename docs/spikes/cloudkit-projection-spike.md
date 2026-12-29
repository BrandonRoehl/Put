# CloudKit projection storage spike (#14)

## Outcome

The production-seam storage architecture from ADR-0005 is implemented and covered by
in-memory Swift Testing tests:

- Canonical local SwiftData store, always opened with `cloudKitDatabase: .none`.
- Separate projection store, configured with `cloudKitDatabase: .automatic` for production
  and `.none`/in-memory for tests and fakes.
- Stable UUID identities, CloudKit-compatible model shapes, no SwiftData relationships or
  unique constraints, and no cross-store relationships.
- Sync eligibility, lifecycle, remote idempotent application, and local-only exclusion verified
  without touching the network.

Real CloudKit transport could not be verified on the implementation Mac because no iCloud account
is signed in. CloudKit entitlements are deliberately not added to the targets yet so all three
schemes keep building without iCloud provisioning; #13 completes entitlement wiring and activates
the toggle. ADR-0005 and the feature docs already describe this topology, so no ADR decision was
changed.

## Architecture

### Models

Canonical schema (`CanonicalSchema` in `Put/Models/CanonicalModels.swift`):

| Model | Purpose | Key fields |
| --- | --- | --- |
| `Putboard` | Clipboard History and custom Putboards | `id: UUID` (Clipboard History fixed to `00000000-0000-0000-0000-000000000001`), `isClipboardHistory`, `name`, `colorHex`, `orderIndex`, `updatedAt` |
| `Register` | Canonical snapshot record | `id: UUID`, `putboardID: UUID?` (stable-ID ownership), `kindRawValue`, `text`, `localPayload: Data?`, `isSyncEligible`, `captureTime`, `entryTime`, `updatedAt` |
| `AppSetting` | Local settings, including history capacity | `key`, `value`, `updatedAt` |

Projection schema (`ProjectionSchema` in `Put/Models/ProjectedModels.swift`):

| Model | Purpose | Key fields |
| --- | --- | --- |
| `ProjectedPutboard` | CloudKit Putboard projection | `id: UUID`, `isClipboardHistory`, `name`, `colorHex`, `orderIndex`, `updatedAt` |
| `ProjectedRegister` | CloudKit Register projection | `id: UUID`, `putboardID: UUID?`, `kindRawValue`, `text`, `captureTime`, `entryTime`, `updatedAt` |
| `ProjectedHistoryCapacity` | Shared history capacity singleton | fixed `id: UUID` (`...0002`), `capacity: Int`, `updatedAt` |

All stored attributes are optional or have defaults; there are no relationships and no unique
constraints. `ProjectedRegister` structurally has no local payload, Source-app, or eligibility
flag, and `ProjectionSchema` has no generic setting model, so local-only payloads and non-capacity
settings cannot enter the projection. Future tickets can extend the snapshot DTOs in
`Put/Models/Snapshots.swift` and both schemas with additional optional/defaulted attributes
without changing the container topology.

### Seams

- `PutStore` (`Put/Stores/PutStore.swift`) is the canonical-store protocol for capture/UI code:
  Putboard/Register CRUD by stable ID, setting read/write, history capacity, `projectionSnapshot()`,
  and idempotent `applyRemote*` methods. `SwiftDataPutStore` is the SwiftData implementation.
- `PutStoreConfiguration.canonical(...)` always passes `cloudKitDatabase: .none`.
  `PutStoreConfiguration.projection(...)` passes `.automatic` when enabled and `.none` for
  in-memory/tests. The documented placeholder container is `iCloud.com.brandonroehl.Put`.
- `SyncProjectionController` owns projection lifecycle. Enabling creates a transport through the
  injected factory and uploads `store.projectionSnapshot()`; disabling calls `stop()` and releases
  the transport while leaving the canonical `PutStore` untouched. `refreshFromStore()` projects
  local changes while enabled and is a no-op while disabled; re-enabling re-uploads the full
  eligible canonical snapshot. A failed enable stops/release the transport and leaves the toggle
  off. No capture/store code writes to projection models directly.
- `ProjectionTransport` is the projection seam. `SwiftDataProjectionTransport` is the SwiftData
  implementation: full-snapshot upsert by stable ID, pruning records absent from the canonical
  snapshot, plus `currentSnapshot()` and `stop()`. Tests use a fake transport or an in-memory
  `.none` SwiftData container.
- Remote application lives on `PutStore` (`applyRemotePutboard`, `applyRemoteRegister`,
  `applyRemoteHistoryCapacity`, `applyRemote`); `SyncProjectionController.applyRemote` delegates
  to it. Upserts match only by stable UUID: reapplying is idempotent, distinct IDs with identical
  content both survive, and no capture/coalescing rules run. `ProjectionSnapshot` carries only
  eligible Putboards, eligible Register payloads with `putboardID`, and history capacity.

### Standard automatic merge behavior

SwiftData/CloudKit's standard automatic merging is the only conflict behavior. Put does not
present Keep iCloud / Keep Local prompts and does not expose Synchronize Now, Last sync, or
transfer progress. The projection contract is stable-ID upsert and `putboardID` ownership;
remote imports never content-deduplicate. One spike limitation for #13: projection upload is a
full-snapshot upsert plus prune, so #13 must apply imported remote projection changes to canonical
storage before reconciling/pruning local snapshots (or distinguish local deletions from remote
records in its sync plan).

## CloudKit container and manual setup for #13

Chosen/placeholder values (from `Config/Put.xcconfig` and `PutStoreConfiguration`):

- Container: `iCloud.com.brandonroehl.Put`
- Bundle ID: `com.brandonroehl.Put`
- Development team: `V7JGZY6Z4Z`

Steps for the human/Apple Developer account:

1. In Apple Developer portal → Identifiers → iCloud Containers, create
   `iCloud.com.brandonroehl.Put`.
2. In Identifiers → App IDs, select/create `com.brandonroehl.Put`, enable iCloud with CloudKit,
   and assign the container. If `Local.xcconfig` overrides the bundle ID, create matching App ID
   and container and update `PutStoreConfiguration.cloudKitContainerIdentifier` and the
   entitlement below.
3. Add `Config/Put.entitlements` and set `CODE_SIGN_ENTITLEMENTS = Config/Put.entitlements` on all
   three app targets (`Put`, `Put Copy-Only`, `Put MAS`) in `Put.xcodeproj/project.xcproj`.
   Minimum entitlement contents:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.developer.icloud-services</key>
    <array>
        <string>CloudKit</string>
    </array>
    <key>com.apple.developer.icloud-container-identifiers</key>
    <array>
        <string>iCloud.com.brandonroehl.Put</string>
    </array>
</dict>
</plist>
```

4. Keep the distribution matrix unchanged: `Put` and `Put Copy-Only` have App Sandbox off;
   `Put MAS` has App Sandbox on. For the sandboxed MAS target add
   `com.apple.security.network.client` if provisioning/network access requires it, and enable
   Push Notifications/remote notifications capability if CloudKit change delivery needs it.
   Automatic signing must provision all three targets with the iCloud container; allow Xcode to
   add/refresh the `com.apple.developer.icloud-container-environment` value from the profile.
5. Use `PutStoreConfiguration.projection(cloudKitEnabled: true)` only in #13's enabled path.
   Confirm all three schemes still build without a signed-in iCloud account and check embedded
   entitlements with `codesign -d --entitlements :- <built Put.app>`. Do not enable network in
   unit tests.

## In-memory verification performed

Commands run on `ticket-14`:

```sh
xcodebuild -project Put.xcodeproj -scheme Put -configuration Debug -destination 'platform=macOS' build
xcodebuild -project Put.xcodeproj -scheme 'Put Copy-Only' -configuration Debug -destination 'platform=macOS' build
xcodebuild -project Put.xcodeproj -scheme 'Put MAS' -configuration Debug -destination 'platform=macOS' build
xcodebuild -project Put.xcodeproj -scheme Put -configuration Debug -destination 'platform=macOS' test
xcrun swift-format lint -r Put PutTests
```

Tests added in `PutTests/StorageModelTests.swift`, `PutTests/PutStoreTests.swift`,
`PutTests/SyncProjectionTests.swift`, and `PutTests/SwiftDataProjectionTests.swift` verify:

- Model schemas have no unique constraints, no relationships, and only optional/defaulted
  attributes; projection schema excludes local-only fields and generic settings.
- Canonical config is `.none`; projection config is `.automatic` only when enabled and `.none`
  in-memory tests.
- File-backed canonical store persists across reopening with CloudKit disabled.
- Enabling uploads existing eligible Clipboard History/custom Putboards, eligible Registers with
  stable `putboardID` ownership, and history capacity.
- Disabling stops transport while canonical data survives; local changes while disabled are
  retained and projected on re-enable (including updates, additions, deletions, and capacity).
- Local-only Registers, payload-bearing Registers, and settings other than history capacity never
  enter the projection snapshot or in-memory projection store.
- Remote Putboard/Register/capacity application is idempotent by stable UUID, updates by ID,
  never content-deduplicates distinct IDs, and runs no capture rules.
- Failed enable reverts to off and leaves canonical storage intact; stopped transports reject
  uploads.

## Remaining manual CloudKit steps (human prerequisite)

Real CloudKit verification needs a signed-in developer account, container/entitlements, and a
signed-in iCloud account; #13 wires the app's toggle/status UI to the projection seam.

1. Complete the portal container/App ID setup and add entitlements/capability for all three
   targets as above; verify builds and embedded entitlements.
2. Sign in to iCloud on two Macs (or two user accounts/devices) and run the app build with
   #13's toggle (or a temporary signed harness using `SyncProjectionController` and
   `PutStoreConfiguration.projection(cloudKitEnabled: true)`).
3. Seed canonical data on Mac A: Clipboard History, a custom Putboard, an eligible text/link
   Register, a Local-only image/file Register, a non-capacity setting, and a changed history
   capacity. Enable sync and confirm in CloudKit Dashboard that only eligible Putboards,
   Registers with ownership, and the capacity record appear after initial upload; local-only
   and other settings must be absent.
4. Disable sync on Mac A, add/update/delete eligible data and change capacity while disabled,
   confirm canonical data remains, then re-enable and verify the changes appear remotely.
5. On Mac B, confirm remote records import into canonical storage once per stable ID without
   capture rules or content coalescing; create two distinct IDs with identical content and
   confirm both survive; confirm Local-only Registers and non-capacity settings are absent.
6. On both signed-in Macs, edit the same eligible record while offline/connected and confirm
   standard automatic SwiftData/CloudKit merging occurs with no custom conflict UI, Synchronize
   Now, Last sync, or transfer progress. Record pass/fail in #14; close #14 and unblock #3 only
   after these checks pass or the human explicitly accepts the remaining limitation.
