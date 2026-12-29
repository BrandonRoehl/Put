# Improve Code Quality Plan

## Context
- Started 2026-12-29. Full review of the vibe-coded Put macOS app.
- Stack: Swift, SwiftUI, AppKit, SwiftData, CloudKit projection. No server ORM, no external network calls besides CloudKit.
- Module under most change: synchronous clipboard capture and iCloud projection. Core domain: Registers, Putboards, History capacity, capture rules, commit planning.
- Tests: 237 Swift Testing `@Test` cases in 66 files under `PutTests`. All pass on 2026-12-29 when built with `MACOSX_DEPLOYMENT_TARGET=27.2` (target default is 27.3, host is 27.2). All three schemes build with that override.
- Production status: local-first menu-bar app with optional iCloud Sync. No direct-paste telemetry, no server.
- Review found and fixed: sync reconciler trap on duplicate CloudKit rows; history capacity contract enforced in UI not store; settings UI showing failed saves; duplicated knowledge clusters; full-table Register scans at up to 100,000 history capacity.
- Intake answers still open: which module ships next, production user count, and scope of future passes.

## Phase Status
| Phase | Skill | Status | Artifact | Date |
|---|---|---|---|---|
| 1 — Build the safety net | working-with-legacy-code | done | TESTING.md + TECH-DEBT.md (GATE) | 2026-12-29 |
| 2 — Make the code readable | clean-code | done | TECH-DEBT.md | 2026-12-29 |
| 3 — Apply named refactorings | refactoring-patterns | done | TECH-DEBT.md | 2026-12-29 |
| 4 — Reduce complexity | software-design-philosophy | pending | TECH-DEBT.md | |
| 5 — Draw the architecture boundary | clean-architecture | pending | ARCHITECTURE.md | |
| 6 — Lock in the habits | pragmatic-programmer | in-progress | TECH-DEBT.md | 2026-12-29 |
| 7 — Make it survive production | release-it | pending | RELIABILITY.md | |
| 8 — Size for real load | system-design | pending | ARCHITECTURE.md + RELIABILITY.md | |
| 9 — Get the data layer right | ddia-systems | pending | ARCHITECTURE.md | |
| Optional — Domain language | domain-driven-design | pending | ARCHITECTURE.md | |
Statuses: pending · in-progress · awaiting-evidence · done · deferred: <reason> · skipped: <reason>

## Key Decisions
| Date | Phase | Decision | Rationale |
|---|---|---|---|
| 2026-12-29 | 1 | Existing tests accepted as the Phase 1 safety net; no new characterization pass before fixes. | Coverage already spans capture, commit, sync, settings, and files. |
| 2026-12-29 | 2/6 | Fix duplicate CloudKit-id crash, capacity contract, silent save failures, knowledge duplication, and full-table scans now. | All small, localized, and backed by existing tests. |
| 2026-12-29 | 6 | View-level `try?` on move/delete stays in Debt Ledger, not fixed in this pass. | Needs a user-visible error design decision. |
| 2026-12-29 | 1 | Invalid remote history capacity is ignored, not persisted or reset to default. | Remote garbage must not overwrite the user's local choice. |
| 2026-12-29 | 1 | Duplicate projection rows resolve by newer `updatedAt`; nil date loses; stable field tie-break. | CloudKit models have no unique constraint, so merge can duplicate stable ids. |
| 2026-12-29 | 1 | Verification used `MACOSX_DEPLOYMENT_TARGET=27.2` override on the 27.2 host. All 3 schemes built, all 237 tests passed. | Default target is 27.3. Override proves code green on this host; CI needs a matching host or updated target decision. |

## Next Actions
- [x] Fix TD-01 duplicate CloudKit-id trap in sync reconciler
- [x] Fix TD-02 capacity validation contract
- [x] Fix TD-03 silent settings save failures (General + Rules models)
- [x] Fix TD-04 duplicated knowledge clusters
- [x] Fix TD-05 full-table Register scans
- [ ] TD-06 / TD-07 dead fields and string-keyed modifier persistence (low priority)
- [ ] TD-08 view-level error presentation for move/delete failures
- [ ] TD-09 move NSOpenPanel out of OverlayStore; TD-10 split AppDelegate (low priority)
- [ ] Decide test target deployment version so `xcodebuild test` works without override
- [ ] Phase 4+ passes: deep modules, architecture boundary, reliability, load, data layer
