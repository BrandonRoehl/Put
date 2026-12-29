# Testing

## Test Strategy
- Swift Testing (`@Test`) unit tests in `PutTests`, one file per feature slice. 240 tests in 68 files, roughly 9,300 test lines for roughly 10,400 production lines.
- Fakes and in-memory stores are used at every seam: `StorageFixtures.makeStore()` opens the canonical SwiftData store in memory; `PutStore`, `ProjectionTransport`, `PasteboardAdapter`, `ClipboardClock`, and accessibility/paste seams are injected.
- No CI config file exists in the repo. Verification commands are manual, from `docs/agents/implementation.md`.
- Green gate: all three schemes build and `xcodebuild -project Put.xcodeproj -scheme Put -configuration Debug -destination 'platform=macOS' test` passes.
- Known environment issue on 2026-12-29: default target is macOS 27.3 and host is 27.2. `xcodebuild ... MACOSX_DEPLOYMENT_TARGET=27.2 test` passes on this host. All three schemes build with that override. Decide whether to lower the project target or require a 27.3 CI host.

## Safety Net Map
| Module | Pinned behaviors | Test files | Gaps |
|---|---|---|---|
| Canonical store (`SwiftDataPutStore`) | CRUD, putboard order, move, capacity trim, clear history | `PutStoreTests.swift`, `PutboardStoreTests.swift`, `StorageModelTests.swift`, `CommitTests.swift`, `SwiftDataProjectionTests.swift` | Duplicate projection id handling; remote apply with invalid capacity |
| Capture (`RegisterCaptureProcessor`, `ClipboardMonitor`) | skip reasons, coalescing, retries, byte cap, live rules | `CaptureTests.swift`, `CaptureCoalescingTests.swift`, `CaptureRulesTests.swift`, `CaptureRulesLiveTests.swift`, `CaptureHistoryTests.swift`, `PasteboardAccessCaptureTests.swift`, `FileCaptureTests.swift`, `FileCapTests.swift`, `FileAccountingTests.swift`, `RichTextCaptureTests.swift`, `SnapshotFidelityTests.swift` | None known |
| Commit and Direct Paste | plan pure behavior, pasteboard write, own-write skip, activation wait, fallback | `CommitTests.swift`, `PlainProjectionCommitTests.swift`, `DirectPasteCoordinatorTests.swift`, `DirectPastePlanningTests.swift`, `DirectPasteToggleTests.swift`, `DirectPasteTestSupport.swift`, `BuildGatingTests.swift` | `backgroundCapturePaused` is carried but never asserted |
| Overlay and search | selection, search, Putboard cycling, quick paste, layout | `OverlayStoreTests.swift`, `OverlaySearchTests.swift`, `OverlayPutboardTests.swift`, `OverlayLayoutTests.swift`, `QuickPasteTests.swift`, `AppearanceAndToastTests.swift`, `CardMetadataTests.swift` | View-level error presentation |
| Sync projection | baseline reconcile, remote apply, deletion, capacity, clear, duplicate-id collapse | `SyncProjectionTests.swift`, `SyncReconciliationTests.swift`, `SyncEligibilityTests.swift`, `SyncCapacityAndClearTests.swift`, `SyncModelTests.swift`, `SyncOverlayWiringTests.swift`, `SyncTestSupport.swift`, `SyncEntitlementsTests.swift`, `SwiftDataProjectionTests.swift`, `SyncDuplicateIdentityTests.swift` | Real two-Mac CloudKit sync |
| Settings models | General, Rules, Shortcuts, persistence, save-failure behavior | `GeneralSettingsModelTests.swift`, `GeneralSettingsSoundTests.swift`, `GeneralSettingsPersistenceTests.swift`, `CaptureRulesModelTests.swift`, `CaptureRulesModelPersistenceTests.swift`, `DirectPasteSettingsTests.swift`, `ShortcutsSettingsModelTests.swift`, `ShortcutsPersistenceTests.swift`, `ShortcutsIntegrationTests.swift`, `ShortcutValidationTests.swift` | None known |
| Store contract and query scope | capacity validation, history/custom isolation, eviction order, scoped fetch | `HistoryCapacityContractTests.swift`, `SwiftDataQueryScopeTests.swift`, `PutStoreTestDouble.swift` | Eviction still loads history payloads to map snapshots |
| Files and references | reference vs copy modes, missing refs, relink, health | `FileReferenceHealthTests.swift`, `FileRelinkTests.swift`, `FileStorageModeTests.swift`, `FileCardMetadataTests.swift`, `FileTestSupport.swift`, `FileTestFixtures.swift` | None known |
| Menus, launch, permissions | menu items, launch reason, pasteboard privacy, shortcuts | `AppMenuTests.swift`, `LaunchReasonTests.swift`, `PasteboardAccessTests.swift`, `PasteboardAccessTestSupport.swift`, `AppMenuTests.swift` | Real Accessibility and TCC prompts need manual check |
| Models and classification | kind classification, load classification | `KindClassificationTests.swift`, `FileMetadata` coverage in `CardMetadataTests.swift` | None known |

## Characterization Backlog
- [x] Duplicate `ProjectedRegister` / `ProjectedPutboard` ids from CloudKit merge (`SyncDuplicateIdentityTests.swift`)
- [x] Invalid remote history capacity (`HistoryCapacityContractTests.swift`)
- [x] Settings persistence failure (`GeneralSettingsPersistenceTests.swift`, `CaptureRulesModelPersistenceTests.swift`)
- [ ] Manual real iCloud two-device round trip per `docs/spikes/cloudkit-projection-spike.md` (high risk, human)

## CI Gates
- No CI config checked in. Gates are the four manual `xcodebuild` commands in `docs/agents/implementation.md`.
