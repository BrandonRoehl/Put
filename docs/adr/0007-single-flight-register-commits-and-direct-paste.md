# Single-flight Register commits and Direct Paste

Selected Register commit, card commit, Quick Paste, and Direct Paste form one latest-action-wins lifecycle. Starting a newer action or dismissing the Register Bin overlay invalidates the previous action; every asynchronous action revalidates its generation and current overlay state after suspension and immediately before user-visible side effects. Cancellation is silent, and an obsolete activation waiter cannot post Command-V or present fallback UI.

This prevents stale Register commits and stale pastes into a previous app while allowing the user's latest intended action to proceed. It applies equally to cached snapshots, newly loaded snapshots, file-health checks, commit-plan preparation, and Direct Paste activation waits.

## Considered Options

- **Allow every requested action to finish**: rejected because overlapping actions can commit twice, use an old selection, or paste after the overlay has moved on.
- **Retain and cancel task handles only**: necessary but insufficient. Cancellation is cooperative, and Direct Paste can dismiss the overlay synchronously before its activation task is returned.
- **Serialize every action to completion**: rejected because it queues obsolete user intent and can paste an old Register after a newer request.
- **Generation-based single flight with retained tasks and post-suspension validation (chosen)**: covers both cooperative cancellation and the synchronous dismissal-before-task-return race.

## Consequences

- Action generations begin before pasteboard writes, activation, completion callbacks, or other side effects that can synchronously dismiss the overlay.
- A task returned after its action was invalidated is cancelled immediately. A stale action never emits a timeout toast merely because it was cancelled.
- Selected actions validate the current Register identity and selection; every action validates presentation, visibility, and generation as applicable before commit or paste.
- Direct Paste retains the build flag and Accessibility requirements of ADR-0011, previous-app activation and MainActor keystroke posting.
- Snapshot-only action reads and off-MainActor planning preserve this lifecycle rather than creating a second asynchronous path.
- Tests use gated loaders, file checks, planners, and activation waiters to prove dismissal, replacement, reopening, and overlapping-action behavior deterministically.
