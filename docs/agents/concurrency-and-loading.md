# Concurrency and loading

Read this before changing Register loading, capture, commit, Direct Paste, file preparation, Sync, polling, or lazy SwiftUI layout. Apply ADR-0006, ADR-0007, and ADR-0008 together with the older Register fidelity, storage, and distribution ADRs that cover the ticket.

The completion bar is exhaustive: every changed asynchronous operation has explicit executor ownership, cancellation behavior, and a deterministic test for its stale-work behavior; every optimization preserves the domain invariants below.

## 1. Establish ownership before adding concurrency

**Do:**

- Identify the caller's executor and the owner of every context, model, pasteboard, view, and mutable transaction before moving work.
- Keep SwiftUI/AppKit state, panels, windows, pasteboard access, and existing MainActor ModelContexts on MainActor.
- Give a background actor exclusive ownership of any separate ModelContext it creates.
- Cross seams with immutable Sendable snapshots and presentation values. Document the invariant behind every `@unchecked Sendable` use and test concurrent use where that invariant matters.
- Make off-MainActor preparation genuinely asynchronous and nonisolated.

**Don't:**

- Treat `async`, `await`, `Task { }`, or a synchronous `nonisolated` function as proof that work left MainActor.
- Send a SwiftData model, ModelContext, NSPasteboard, SwiftUI view, or actor-isolated helper into a child task.
- Detach an existing MainActor store, reconciler, or coordinator and assume its captured objects become safe.
- Broaden an AppKit image/icon optimization until its immutable-use and cache-synchronization invariants are proven.

## 2. Structure tasks and cancellation

**Do:**

- Prefer structured tasks, actors, nonisolated asynchronous modules, `async let` for independent fixed work, and bounded task groups for independent collections.
- Retain handles for unstructured tasks whose lifecycle must be cancelled or awaited.
- Check cancellation at actor entry and between fetch, migration, filter, file, and presentation phases. Keep UI generation checks to reject results that completed too late.
- Bound parallelism by the visible batch or another small fixed limit. Keep dependent operations sequential.
- Use semantic priorities: user-initiated for visible loads and direct actions; utility for polling, Sync, migration, and speculative preparation; background only for non-urgent maintenance.

**Don't:**

- Use `Task.detached`, a dispatch queue, or a higher priority as a substitute for ownership and cancellation. The existing next-turn AppKit focus scheduler is a narrow exception, not a background-work pattern.
- Create one task per Register, representation, file, or History row without a fixed bound.
- Add `async let` to summary→viewport, restore→refresh, or other dependent sequences.
- Assume a cancelled SwiftData call stops mid-fetch; check before and after it and before subsequent expensive work.

## 3. Keep user actions single-flight

**Do:**

- Start an action generation before side effects or callbacks that can dismiss the overlay.
- Invalidate prior selected commit, card commit, Quick Paste, and Direct Paste actions on replacement and dismissal.
- Revalidate generation, presentation, target visibility, and current selection as applicable after each suspension and immediately before commit, paste, or toast.
- Cancel a Direct Paste task immediately if it is returned after synchronous dismissal. Let cancellation return silently.

**Don't:**

- Rely on task cancellation alone to prevent a stale callback.
- Allow two actions to pass validation and then commit sequentially.
- Show timeout or fallback UI for an obsolete Direct Paste action.
- Create a separate asynchronous lifecycle for cached snapshots, offscreen snapshots, commit planning, or file resolution.

## 4. Load by actual need

**Do:**

- Keep fixed and fully visible `HStack`/`VStack` layouts eager. Use lazy layout for user-growable overflowing collections and verify that fit measurement stays bounded.
- Keep ordered lightweight summaries available for navigation while bounding full payloads and card presentation to visible Registers plus small overscan.
- Give one implementation ownership of visible/prepared ranges, in-flight IDs, coalescing, cancellation, and eviction.
- Use cached full snapshots for loaded actions and snapshot-only reads for offscreen actions. Recheck referenced-file health for every action.
- Query only the newest History Register for consecutive duplicate coalescing and only owned overflow rows for capacity eviction.
- Make derived-data migration bounded and resumable. Preserve exact Register Bin order and case/diacritic Search behavior.

**Don't:**

- Materialize every Register or every document's complete searchable text for a viewport, duplicate comparison, eviction, or keystroke.
- Build image thumbnails, rich-text card presentation, or Source app appearance for an action that needs only a snapshot.
- Prefetch the whole Register Bin or retain full presentation for all summary identities.
- Replace every stack with a lazy stack; a natural-width `GeometryReader` can force all children to exist.
- Truncate stored or restored pasteboard representations to make a card cheaper.

## 5. Preserve capture, file, and Sync invariants

**Do:**

- Keep pasteboard reads and canonical admission on MainActor; prepare immutable snapshots off MainActor and return for one atomic save.
- Give staged file ownership to one transaction, preserve occurrence order, balance security-scoped access, and test cleanup at every failure point.
- Keep the original Register and managed files valid until a relink saves successfully.
- Coalesce Sync bursts with one active pass and a trailing pass when mutation occurs during work.
- Keep canonical and CloudKit-projection contexts under explicit ownership and transform projection payloads as Sendable values.

**Don't:**

- Admit partial captures, weaken full-snapshot retries, reorder file occurrences, or remove valid pre-existing files during rollback.
- Allow Local-only Registers or device-local settings into the CloudKit projection.
- Lose a mutation because its refresh arrived during an active Sync pass.
- Introduce a second unowned projection context, custom CloudKit transport, or custom conflict UI as a performance shortcut.

## 6. Verify behavior deterministically

**Do:**

- Use gated loaders, file checks, planners, activation waiters, and stores to hold and release each suspension independently.
- Assert callback count, Register identity, request IDs, in-flight coalescing, cache bounds, executor use, cleanup, and final observable state.
- Test dismissal, replacement, selection change, reopening, A→B→A loading, cancellation before actor entry, and cancellation between phases where applicable.
- Use large fixtures to detect eager fetch shape and unbounded memory/work through observable counts rather than fragile timing thresholds.
- Run new overlay behavior tests through the production Register loading seam and await work explicitly.

**Don't:**

- Use sleeps as proof that stale work finished, weaken assertions to accommodate races, or add another eager-only test path.
- Treat an output-only test as proof that decoding ran off MainActor.
- Require a performance timing threshold on shared CI hardware. Profile manually after deterministic correctness and bounded-work tests pass.

After focused tests, run the full Put test suite and the three documented scheme builds. Manually exercise fast scrolling, overlapping commits, Direct Paste dismissal/reopening, large captures, missing files, and Sync bursts when those paths change.
