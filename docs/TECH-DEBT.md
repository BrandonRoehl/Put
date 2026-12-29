# Technical Debt

## Debt Ledger
| Item | Location | Type | Risk | Effort | Priority | Status |
|---|---|---|---|---|---|---|
| TD-01 `Dictionary(uniqueKeysWithValues:)` traps on duplicate remote CloudKit ids; `currentSnapshot()` also returns duplicates | `Put/Stores/SyncProjectionReconciler.swift`, `Put/Stores/SwiftDataProjectionTransport.swift` | Correctness / crash | High | 30 min | P0 | done |
| TD-02 History capacity validated in UI and setter only; unvalidated on read and remote apply | `HistoryCapacity` in `CanonicalModels.swift`, `SwiftDataPutStore.swift`, `GeneralSettingsModel.swift` | Contract / data | High | 30 min | P0 | done |
| TD-03 Settings setters update UI then `try?` persist; failure leaves UI lying | `GeneralSettingsModel.swift`, `CaptureRulesModel.swift` | Reliability / correctness | Medium | 30 min | P1 | done |
| TD-04 Duplicated knowledge clusters: `RulesSettings`/`CaptureRules`, `DirectPasteStatus`/`DirectPasteSettings`, pasteboard access status copies, Carbon mask, boolean parsing, file display-name fallback | see Smell Inventory | DRY | Medium | 1-2 h | P1 | done |
| TD-05 Full `Register` table fetch incl. payload on capture, trim, history load at 100,000 capacity | `SwiftDataPutStore.swift`, `+Moves.swift` | Performance / scale | Medium | 1 h | P1 | done |
| TD-06 `CommitPlan.backgroundCapturePaused` threaded but never read; `OverlayStore.filteredRegisters` dead alias | `Put/Commit/CommitPlan.swift:47`, `OverlayStore.swift:64` | Dead code | Low | 10 min | P3 | open |
| TD-07 `PlainTextModifier.settingValue` switches on `displayGlyph` string | `Put/Support/PlainTextModifier.swift` | Fragile persistence | Low | 15 min | P3 | open |
| TD-08 Views swallow move/delete errors with `try?` | `Put/Views/ClipboardHistoryStrip.swift`, `Put/Views/PutboardTabView.swift` | Reliability / UX | Medium | 1 h | P2 | open |
| TD-09 `OverlayStore+Commit` opens `NSOpenPanel`; presentation in state object | `Put/Stores/OverlayStore+Commit.swift` | Architecture | Low | 30 min | P3 | open |
| TD-10 `AppDelegate` 250-line composition root | `Put/App/AppDelegate.swift` | Maintainability | Low | 1 h | P3 | open |
| TD-11 Test target macOS 27.3 blocked on 27.2 host | `Put.xcodeproj` | Environment | High for confidence | 10 min | P1 | mitigated: works with `MACOSX_DEPLOYMENT_TARGET=27.2`; decide target version |

## Smell Inventory
| Smell | Location | Refactoring | Status |
|---|---|---|---|
| Twin structs `RulesSettings` and `CaptureRules` | `CaptureRules.swift`, `CaptureRulesModel.swift` | `CaptureRules` is now a typealias of `RulesSettings`; one `isExcluded` and one value | done |
| Twin views `DirectPasteStatus` and `DirectPasteSettings` | `DirectPasteSettings.swift` | `DirectPasteSettings` stores one `status`; others forward | done |
| Status copies in pasteboard access model | `PasteboardAccessStatus.swift`, `PasteboardAccessController.swift` | Settings/banner/controller forward to one status | done |
| Duplicate Carbon modifier mask mapping | `PlainTextModifier.swift`, `ShortcutValidation.swift` | `PlainTextModifier.carbonModifierMask` calls `ShortcutValidation.carbonModifiers(for:)` | done |
| Duplicate boolean string parsing | `PutStore+DeviceSettings.swift` | Shared `BooleanSettingParser.parse(_:default:)` used by `directPasteEnabled()` and `boolSetting` | done |
| File display-name fallback in three places | `FileStorageModels.swift`, `FileReferenceService.swift`, `RegisterCardPreviewItemBuilder.swift` | Shared `FileDisplayName.displayName(for:usePathWhenUnnamed:)` | done |
| Capacity validation in three places | `SwiftDataPutStore.swift`, `GeneralSettingsModel.swift` | Single `HistoryCapacity.isAllowed` / `validated` | done |
| Settings setters publish before save | `GeneralSettingsModel.swift`, `CaptureRulesModel.swift` | Persist first, publish after success | done |
| Full-table Register fetch | `SwiftDataPutStore.swift`, `+Moves.swift`, `+Putboards.swift` | `registers(onPutboard:)` protocol requirement + `#Predicate` scoped fetches; eviction sorts models directly without snapshot payload decode | done |
| `applyRemote` bypassed duplicate identity collapse | `SwiftDataPutStore.swift` | Deduplicate remote boards and registers before applying | done |
| Rules save not atomic | `PutStore+DeviceSettings.swift` | Batch `setSettings` writes all keys in one save | done |

## Sprout / Wrap Register
No new wrappers added in this pass. Existing seams (`PutStore`, `ProjectionTransport`, `PasteboardAdapter`, `ClipboardClock`) already cover the change points. New test double `PutStoreTestDouble` wraps a real store for failure injection.

## Debt Budget & Broken-Windows Policy
- Budget: one focused cleanup pass now (about 2-4 hours total). P0/P1 from the review only.
- Broken windows: no untracked `TODO`/`FIXME`; every deferred item lives in this ledger with a priority.
- No silent fix of behavior changes without a test. Structural and behavior changes stay in separate commits.

## Adopted Conventions
- One rule, one authoritative place. A derived boolean or label is a computed property on the value type, never a copied stored field.
- Validate at the store boundary as well as in the UI, especially for remote input.
- Settings setters persist first, then publish state, or surface the failure. Multi-key settings save in one batch.
- Never force a trap on data that can come from CloudKit.
