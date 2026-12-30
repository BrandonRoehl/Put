# Share Register Search across the Register Bin overlay, App Intents and MCP

The three consumers use the same background Search actor for a canonical
store. It reads committed data through independent SwiftData contexts on
the same ModelContainer. No context or managed model crosses actors.
Each fetch uses a fresh context so partial projections cannot contaminate
later reads. Viewport loading and commit reads remain independent.

Nonempty searches wait for bounded, resumable searchable-text backfill
before applying the same storage predicate. Cancelling an obsolete query
must never publish its results or leave another consumer with partial
matches. Empty queries can list Registers without waiting for migration.

Each consumer supplies its accessible scope and rechecks access after
suspension. Only the overlay honors Session unlock. The overlay and App
Intents break equal entry times by Register Bin order then UUID. MCP uses
UUID directly. Each consumer retains its own filters, limits and result
shape. Matching is shared even when the projections differ.

The overlay keeps one ordered set of unfiltered summaries for its current
scope and presentation. Ordinary keystrokes fetch only matches. Saved
mutations, Sync imports, changes to scope or access, and dismissal
invalidate reuse. The overlay owns focus, scrolling and viewport state.
Search owns query replacement and rejects obsolete completions.

## Considered options

- Separate synchronous reads in MCP and App Intents could return incomplete
  matches during migration and perform unbounded work on MainActor.
- A persistent second index would duplicate the projection in ADR-0009 and
  require another migration and invalidation strategy.
- Shared asynchronous matching requires callers to revalidate access after
  suspension, but keeps one matching rule and migration lifecycle. This
  refines ADR-0009 without changing its ordering or normalization rules.
