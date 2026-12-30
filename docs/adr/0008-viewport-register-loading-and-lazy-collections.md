# Viewport Register loading and lazy collections

Put separates lightweight Register identities from full Register payloads and card presentation. The Register Bin overlay may retain ordered summaries for navigation, but full snapshots and card presentation are limited to a bounded visible-plus-overscan window with coalesced, latest-only, cancellable reads. Actions use cached or newly loaded full snapshots without constructing card presentation. Lazy SwiftUI stacks are reserved for user-growable overflowing collections; fixed and fully visible layouts stay eager.

This bounds memory and loading work at the supported 100,000-Register History capacity without weakening full pasteboard fidelity, Search behavior, selection, or Quick Paste.

## Considered Options

- **Eagerly load every Register and presentation**: rejected because payload bytes, image decoding, rich-text conversion, and file checks grow with Register Bin size.
- **Load only the exact viewport without request ownership**: rejected because it produces placeholder flashes, immediate eviction, duplicate reads, and stale actor work.
- **Use lazy stacks everywhere**: rejected because fixed layouts gain nothing, and natural-width measurement can force a supposedly lazy row to instantiate every child.
- **Unbounded prefetch**: rejected because it increases memory and allows speculative work to delay visible reads and commits.
- **Bounded viewport loading with explicit lazy-layout use (chosen)**: keeps full-payload memory predictable while preserving navigation through lightweight identities.

## Consequences

- Visible-range geometry and prepared-range geometry are distinct. Overscan is small and clamped, and distant full payloads are evicted.
- One loading implementation owns in-flight IDs, request coalescing, cancellation, and cache eviction. Summary and viewport paths cannot independently duplicate the same read.
- Commit and Quick Paste require the complete Register snapshot and fresh file-health validation, not image thumbnails or Source app appearance.
- Unsearched summaries do not wait for whole-store derived-data migration. Backfill is bounded and resumable; Search never silently treats a partial migration as complete.
- Storage-driven Search preserves case/diacritic matching and exact Register Bin order without materializing every document's full searchable text for each query.
- Fixed card, toast, placeholder, Settings, and outer-control stacks remain eager. Overflowing Register Bin tabs require bounded fit detection that does not instantiate every tab.
- Overlay behavior tests use the production loading seam through production and local adapters. A separate eager production lifecycle is not retained merely to simplify tests.
- Presentation optimizations never truncate or discard representations from the stored or restored full pasteboard snapshot required by ADR-0003.
