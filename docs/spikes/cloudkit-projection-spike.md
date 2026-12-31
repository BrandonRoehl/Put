# CloudKit projection storage spike (#14)

> **Historical evidence (pre-#88, recorded 2026-12-30).** The three-target references
> below describe the repository state when this spike was validated. The current
> distribution matrix has two builds, **Put** (Direct) and **Put MAS**, per
> [ADR-0011](../adr/0011-direct-and-mac-app-store-distribution.md) and
> [Direct updates](../features/direct-updates.md).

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
is signed in and no matching development provisioning profile is installed. Ticket #13 now wires
`Config/Put.entitlements` (CloudKit service, `iCloud.com.brandonroehl.Put` container, and sandboxed
network client) into all three app targets and activates the Sync toggle, availability checker, and
baseline-based reconciliation. ADR-0005 and the feature docs already describe this topology, so no
ADR decision was changed.

## Architecture

### Models

Canonical schema (`CanonicalSchema` in `Put/Models/Storage/CanonicalModels.swift`):

| Model | Purpose | Key fields |
| --- | --- | --- |
| `RegisterBin` | Clipboard History and custom Register Bins | `id: UUID` (Clipboard History fixed to `00000000-0000-0000-0000-000000000001`), `isClipboardHistory`, `name`, `colorName`, `orderIndex`, `updatedAt` |
| `Register` | Canonical snapshot record | `id: UUID`, `registerBinID: UUID?` (stable-ID ownership), `kindRawValue`, `text`, `localPayload: Data?`, `isSyncEligible`, `captureTime`, `entryTime`, `updatedAt` |
| `AppSetting` | Local settings, including history capacity | `key`, `value`, `updatedAt` |

Projection schema (`ProjectionSchema` in `Put/Models/Storage/ProjectedModels.swift`):

| Model | Purpose | Key fields |
| --- | --- | --- |
| `ProjectedRegisterBin` | CloudKit Register Bin projection | `id: UUID`, `isClipboardHistory`, `name`, `colorName`, `orderIndex`, `updatedAt` |
| `ProjectedRegister` | CloudKit Register projection | `id: UUID`, `registerBinID: UUID?`, `kindRawValue`, `text`, `captureTime`, `entryTime`, `updatedAt` |
| `ProjectedHistoryCapacity` | Shared history capacity singleton | fixed `id: UUID` (`...0002`), `capacity: Int`, `updatedAt` |

All stored attributes are optional or have defaults; there are no relationships and no unique
constraints. `ProjectedRegister` structurally has no local payload, Source-app, or eligibility
flag, and `ProjectionSchema` has no generic setting model, so local-only payloads and non-capacity
settings cannot enter the projection. Future tickets can extend the snapshot DTOs in
`Put/Models/Snapshots/Snapshots.swift` and both schemas with additional optional/defaulted attributes
without changing the container topology.

### Seams

- `PutStore` (`Put/Stores/PutStore/PutStore.swift`) is the canonical-store protocol for capture/UI code:
  Register Bin/Register CRUD by stable ID, setting read/write, history capacity, `projectionSnapshot()`,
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
- Remote application lives on `PutStore` (`applyRemoteRegisterBin`, `applyRemoteRegister`,
  `applyRemoteHistoryCapacity`, `applyRemote`); `SyncProjectionController.applyRemote` delegates
  to it. Upserts match only by stable UUID: reapplying is idempotent, distinct IDs with identical
  content both survive, and no capture/coalescing rules run. `ProjectionSnapshot` carries only
  eligible Register Bins, eligible Register payloads with `registerBinID`, and history capacity.

### Standard automatic merge behavior

SwiftData/CloudKit's standard automatic merging is the only conflict behavior. Put does not
present Keep iCloud / Keep Local prompts and does not expose Synchronize Now, Last sync, or
transfer progress. The projection contract is stable-ID upsert and `registerBinID` ownership;
remote imports never content-deduplicate. #13 resolves the spike's full-snapshot prune limitation
with a device-local projection baseline (`ProjectionSyncBaseline`): before each upload,
`SyncProjectionReconciler` merges remote additions/updates/deletions into canonical storage by
stable ID while preserving local-only Registers, pending local changes, and canonical deletion
intent. The baseline is stored as a device-local `AppSetting` and never enters the projection.

## CloudKit container and manual setup for #13

Chosen/placeholder values (from `Config/Put.xcconfig` and `PutStoreConfiguration`):

- Container: `iCloud.com.brandonroehl.Put`
- Bundle ID: `com.brandonroehl.Put`
- Development team: `V7JGZY6Z4Z`

Configuration completed in #13 and human prerequisites:

1. In Apple Developer portal → Identifiers → iCloud Containers, create
   `iCloud.com.brandonroehl.Put`.
2. In Identifiers → App IDs, select/create `com.brandonroehl.Put`, enable iCloud with CloudKit,
   and assign the container. If `Local.xcconfig` overrides the bundle ID, create matching App ID
   and container and update `PutStoreConfiguration.cloudKitContainerIdentifier` and
   `Config/Put.entitlements`.
3. `Config/Put.entitlements` is present and `CODE_SIGN_ENTITLEMENTS =
   Config/Put.entitlements` is set on all three app targets (`Put`, `Put Copy-Only`, `Put MAS`).
   Contents:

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
    <key>com.apple.security.network.client</key>
    <true/>
</dict>
</plist>
```

4. Distribution matrix is unchanged: `Put` and `Put Copy-Only` have App Sandbox off; `Put MAS`
   has App Sandbox on. `com.apple.security.network.client` is present for the sandboxed MAS
   target. Push Notifications/remote notifications capability is still a human step if CloudKit
   change delivery requires it once the container/App ID is provisioned. Automatic signing must
   provision all three targets with the iCloud container; allow Xcode to add/refresh the
   `com.apple.developer.icloud-container-environment` value from the profile.
5. The enabled path uses `PutStoreConfiguration.projection(cloudKitEnabled: true)` with the
   persistent `PutProjection.store` file. Unit tests use in-memory/fake transports and never touch
   the network.
6. Local Debug builds in `Config/Put.xcconfig` set `CODE_SIGNING_ALLOWED[config=Debug] = NO` and
   `CODE_SIGNING_REQUIRED[config=Debug] = NO` because the installed machine has no provisioning
   profile matching the iCloud entitlement (`xcodebuild` reports `No profiles for
   'com.brandonroehl.Put' were found` and `"Put" requires a provisioning profile` with automatic
   or manual/ad-hoc signing). Entitlements remain configured for signed Release/archive builds;
   signed Debug runs require a matching Development profile (or `-allowProvisioningUpdates`).
   Embedded entitlements were verified by ad-hoc signing a copy of the built app with
   `codesign --force --sign - --entitlements Config/Put.entitlements` and inspecting
   `codesign -d --entitlements :-`: CloudKit service, container identifier, and network client
   are embedded.

## In-memory verification performed

Commands run on `ticket-14`:

```sh
xcodebuild -project Put.xcodeproj -scheme Put -configuration Debug -destination 'platform=macOS' build
xcodebuild -project Put.xcodeproj -scheme 'Put Copy-Only' -configuration Debug -destination 'platform=macOS' build
xcodebuild -project Put.xcodeproj -scheme 'Put MAS' -configuration Debug -destination 'platform=macOS' build
xcodebuild -project Put.xcodeproj -scheme Put -configuration Debug -destination 'platform=macOS' test
xcrun swift-format lint -r Put PutTests
```

Tests added in `PutTests/Models/Storage/StorageModelTests.swift`,
`PutTests/Stores/PutStore/PutStoreTests.swift`,
`PutTests/Stores/Projection/SyncProjectionTests.swift`, and
`PutTests/Stores/Projection/SwiftDataProjectionTests.swift` verify:

- Model schemas have no unique constraints, no relationships, and only optional/defaulted
  attributes; projection schema excludes local-only fields and generic settings.
- Canonical config is `.none`; projection config is `.automatic` only when enabled and `.none`
  in-memory tests.
- File-backed canonical store persists across reopening with CloudKit disabled.
- Enabling uploads existing eligible Clipboard History/custom Register Bins, eligible Registers with
  stable `registerBinID` ownership, and history capacity.
- Disabling stops transport while canonical data survives; local changes while disabled are
  retained and projected on re-enable (including updates, additions, deletions, and capacity).
- Local-only Registers, payload-bearing Registers, and settings other than history capacity never
  enter the projection snapshot or in-memory projection store.
- Remote Register Bin/Register/capacity application is idempotent by stable UUID, updates by ID,
  never content-deduplicates distinct IDs, and runs no capture rules.
- Failed enable reverts to off and leaves canonical storage intact; stopped transports reject
  uploads.

## Ticket #13 verification performed (in-memory)

Commands run on `ticket-13`:

```sh
xcodebuild -project Put.xcodeproj -scheme Put -configuration Debug -destination 'platform=macOS' build
xcodebuild -project Put.xcodeproj -scheme 'Put Copy-Only' -configuration Debug -destination 'platform=macOS' build
xcodebuild -project Put.xcodeproj -scheme 'Put MAS' -configuration Debug -destination 'platform=macOS' build
xcodebuild -project Put.xcodeproj -scheme Put -configuration Debug -destination 'platform=macOS' test
xcrun swift-format lint -r Put PutTests
```

All three Debug builds succeed unsigned under the local Debug signing setting, and the full test
suite passes. Tests in `SyncEligibilityTests`, `SyncModelTests`, `SyncReconciliationTests`,
`SyncCapacityAndClearTests`, `SyncOverlayWiringTests`, `SyncEntitlementsTests`, and
`SyncProjectionTests` cover eligibility/exclusion, stable-ID idempotent upserts, remote imports
without content coalescing, enable/disable and while-disabled changes, availability/setup/upload
failure states, baseline reconciliation of remote updates/deletions without replacing canonical
or local-only records, synchronized capacity/eviction, Clear Clipboard History, overlay/General
callback wiring, presentation/status labels, and entitlement/project configuration.

## Remaining manual CloudKit steps (human prerequisite)

Real CloudKit verification needs a signed-in developer account, container/App ID/provisioning
profiles, and a signed-in iCloud account; #13 wires the app's toggle/status UI and entitlements.

1. Complete the portal container/App ID setup and create/refresh provisioning profiles that
   include the iCloud container for `com.brandonroehl.Put`. Sign all three targets (for local
   Debug, provide a matching Development profile or use `-allowProvisioningUpdates`; enable Push
   Notifications/remote notifications capability if CloudKit change delivery needs it). Verify
   signed builds and embedded entitlements with `codesign -d --entitlements :- <built Put.app>`.
2. Sign in to iCloud on two Macs (or two user accounts/devices) and run the signed app build.
   Check the Sync tab reports Off by default, On after enabling with an available account, and
   iCloud unavailable when signed out.
3. Seed canonical data on Mac A: Clipboard History, a custom Register Bin, an eligible text/link
   Register, a Local-only image/file Register, a non-capacity setting, and a changed history
   capacity. Enable sync and confirm in CloudKit Dashboard that only eligible Register Bins,
   Registers with ownership, and the capacity record appear after initial upload; local-only
   and other settings must be absent.
4. Disable sync on Mac A, add/update/delete eligible data and change capacity while disabled,
   confirm canonical data remains, then re-enable and verify the changes appear remotely and
   are not overwritten by stale remote records.
5. On Mac B, confirm remote records import into canonical storage once per stable ID without
   capture rules or content coalescing; create two distinct IDs with identical content and
   confirm both survive; confirm Local-only Registers and non-capacity settings are absent.
6. On both signed-in Macs, edit the same eligible record while offline/connected and confirm
   standard automatic SwiftData/CloudKit merging occurs with no custom conflict UI, Synchronize
   Now, Last sync, or transfer progress. Also exercise remote deletion/eviction of a
   sync-eligible History Register, local-only eviction, and Clear Clipboard History across
   devices. Record pass/fail in issue #13 (and #14 if revalidating the topology).
