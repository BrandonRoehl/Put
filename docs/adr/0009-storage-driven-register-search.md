# Storage-driven Register Search

Search matches the persisted derived `Register.searchableText` projection
inside SwiftData/CoreData storage with a `localizedStandardContains` predicate.
It is scoped to the active Putboard by default, and the Putboard filter can
widen that scope to the accessible selected Putboards in a single storage
query. Summary queries fetch only lightweight `id` and `entryTime` properties
for the full ordered active identity list and for the matching visible
identity list (plus `putboardID` for a multi-Putboard scope); they never
materialize `searchableText`, snapshot payloads, or local payloads in Swift.
When Register kind, Source app, or capture-date filters are active, the visible
matching query also fetches only the lightweight filter fields
(`kindRawValue`, `sourceAppBundleID`, `sourceAppName`, `captureTime`) and
applies the pure filter rules in Swift; no additional per-Register or
per-keystroke fetch is issued.

## Normalization and locale

Search keeps the existing case-insensitive, diacritic-insensitive substring
semantics. The stored derived text and the query are compared by the storage
predicate using Foundation's locale-aware localized string search, which
handles composed/decomposed Unicode equivalence, accented text, and literal
punctuation without wildcard interpretation. Matching uses the active locale,
matching the previous in-memory `String.range(of:options:locale:.current)`
behavior.

No additional persisted normalized search column is introduced. A second
locale-folded projection would duplicate the derived data from #63, require a
second backfill or marker migration, and could become stale when the user's
locale changes. Reusing the single `searchableText` projection keeps migration
bounded and schema changes out of the canonical/projection model.

## Ordering and cancellation

Single-Putboard summary rows are sorted with the same Putboard order as
unsearched summaries: newest `entryTime` first, then `id.uuidString` ascending
as the stable tie-breaker. Multi-Putboard results sort by `entryTime`
descending, then the selected Putboards' order, then stable `id.uuidString`
ascending. An empty query always shows the active Putboard's normal list and
ignores every filter group. Filter groups do not alter ordering.

Cancellation is checked before each storage fetch, after each fetch, and
between lightweight row collection and sorting so an obsolete query, filter,
or scope change stops before the next phase. A Putboard filter change runs one
query over the selected Putboards rather than one fetch per Putboard or per
keystroke of another query. Distinct Source app filter choices are loaded from
the selected accessible Putboard scope with lightweight Source app fields once
per scope load; ordinary query keystrokes reuse those choices.

## Consequences

- Search requests remain storage-driven without fetching every document's full
  searchable text.
- Putboard scope changes, including filter selections, are consumed from the
  shared accessible-Putboard seam so inaccessible/locked Putboards never enter
  the predicate, Source app choices, or other filter choices. Search never
  reads lock storage directly; overlay session unlocking exposes a locked
  Putboard to search until overlay dismissal re-locks it and refreshes the
  scope and filter choices.
- Kind, Source app, and capture-date filters combine with the query and
  Putboard scope under one pure Sendable `SearchFilters` model; missing Source
  app or capture time excludes a Register only while that filter group is
  active, and date presets use local calendar day boundaries.
- Query or filter replacement cancels obsolete loader work, and generation plus
  scope checks in the overlay reject late completions before they can replace
  results, selection, or scroll state.
- Legacy rows continue to migrate through the #63 bounded batched backfill and
  completion marker before any searched summary is returned.
- `ProjectionSchema` and local-only eligibility are unchanged; derived search
  text remains canonical-local only.
