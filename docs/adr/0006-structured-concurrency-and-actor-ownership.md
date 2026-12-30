# Structured concurrency and actor ownership

Put's app targets default to MainActor, while Register loading, capture preparation, commit planning, file work, and Sync contain expensive synchronous work. Put will keep SwiftUI/AppKit state, pasteboard access, and existing SwiftData contexts on MainActor; move pure preparation behind nonisolated asynchronous interfaces that exchange Sendable values; and use structured Swift concurrency with cooperative cancellation. A background actor may own a separate SwiftData context only when that actor has exclusive context ownership.

This makes executor ownership explicit instead of assuming that `async`, `await`, or `Task { }` moves work off MainActor. It also preserves the canonical-local/CloudKit-projection split in ADR-0005 and the full-snapshot guarantees in ADR-0003.

## Considered Options

- **Keep expensive work synchronous on MainActor**: simplest, but large payloads, file copies, and full-store reconciliation can block UI.
- **Wrap existing objects in detached tasks or GCD**: rejected because it obscures actor ownership, cancellation, priority inheritance, and SwiftData/AppKit safety.
- **Move every store to a background actor now**: rejected as an unnecessarily broad change. A separately owned context can be introduced later where value preparation is insufficient.
- **Structured value preparation with explicit ownership (chosen)**: keeps UI and storage invariants localized while allowing independent CPU and file work to leave MainActor safely.

## Consequences

- A synchronous `nonisolated` function still runs on its caller's executor; an actual asynchronous boundary is required for off-MainActor preparation.
- SwiftData models and contexts never cross into child tasks. Cross-seam inputs and results are immutable snapshots or other Sendable values.
- An actor-isolated operation checks cancellation at entry and between expensive phases. UI generation checks remain necessary to reject stale results, but they do not replace cancellation inside the actor.
- Parallel work uses bounded structured task groups. Dependent operations remain sequential.
- Semantic priorities describe intent: user-initiated for visible loads and direct actions, utility for polling, Sync, migration, and speculative preparation. Priority is not a remedy for blocking work.
- An `@unchecked Sendable` declaration requires a documented immutability or synchronization invariant and tests that exercise it. It is not proof that an AppKit object is race-free.
- Concurrency changes include deterministic executor and suspension tests rather than relying on sleeps or wall-clock timing.
