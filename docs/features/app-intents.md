# App Intents and Shortcuts actions

Put exposes App Intents and App Entities so Shortcuts automations and Siri can read
Putboards and Registers, create Text and Link Registers, organize Registers, and
open the Putboard overlay. All intents use the single canonical local store
through shared app services, so intent work never creates a second SwiftData
container and sees the same data as the overlay.

## Available actions

- **Open Put** — opens the Putboard overlay through the same presentation path as
  Activate Put and the menu-bar icon. No setup is required.
- **Get Latest Register** — returns the newest matching accessible Register as a
  `Register` result, or no result when nothing matches.
  - **Kind** (optional, default Any): Any, Text, Rich Text, Link, Image, or Files.
  - **Putboard** (optional): choose an accessible Putboard. When omitted, all
    accessible Putboards are searched.
- **Search Registers** — searches accessible Registers and returns matching
  `Register` entities in deterministic newest-entered order.
  - **Query**: text matched with Put's case- and diacritic-insensitive
    searchable-text rules, including Register text, links, file names, and Source
    app name. An empty query matches all accessible Registers.
  - **Putboard** (optional): restrict results to one accessible Putboard. A
    missing or locked Putboard is rejected instead of falling back to all
    Putboards.
  - **Kind** (optional, default Any): Any, Text, Rich Text, Link, Image, or Files.
  - **Limit** (optional, default 10, bounded 1–50): maximum results returned.
- **Create Text Register** — creates a sync-eligible Text Register from a
  UTF-8 plain-text snapshot containing the complete input text.
  - **Text**: required; blank or whitespace-only text is rejected with a clear
    error and nothing is saved.
  - **Putboard** (optional): destination accessible Putboard. When omitted, the
    new Register enters Clipboard History.
- **Create Link Register** — creates a sync-eligible Link Register with a
  `public.url` snapshot representation containing the absolute URL string.
  - **URL**: required absolute URL with a scheme, such as
    `https://example.com/article`. Blank, relative, `file:`, and malformed URLs
    are rejected with clear errors and nothing is saved.
  - **Putboard** (optional): destination accessible Putboard. When omitted, the
    new Register enters Clipboard History.
- **Move Register to Putboard** — moves an existing accessible Register to an
  accessible Putboard and returns the updated `Register` entity. Parameter
  summary: “Move Register to Putboard” using “Move [Register] to [Putboard]”.
  A Register produced by Get Latest Register or Search Registers chains directly
  into the Register parameter.

All six intents appear in Shortcuts.app with readable titles, descriptions,
parameter summaries, and result display names. They work in Direct, Copy-Only,
and Mac App Store builds because they never use Accessibility or Direct Paste.

## App Shortcuts and example phrases

Open Put and Get Latest Register are registered as App Shortcuts with example
phrases, so they appear in Shortcuts.app and Siri without user setup:

- Open Put: “Open Put”, “Show Put”, “Open Put overlay”
- Get Latest Register: “Get latest register from Put”, “Get latest Put
  register”, “Get latest clipboard item from Put”

Search Registers, Create Text Register, Create Link Register, and Move Register
to Putboard appear in Shortcuts.app as regular actions with parameter summaries
and do not require zero-configuration Siri phrases. Example Shortcut: “Get Latest
Register” or “Search Registers” → “Move Register to Putboard” to a Putboard such
as “Work”. Users can also add any action to their own shortcuts and provide
Putboard, kind, limit, or input values.

## Move semantics and refresh

Move Register to Putboard uses the same canonical move operation as drag-and-drop
and context-menu moves:

- Both the source Register and destination Putboard must exist and be
  accessible. A missing Register or Putboard returns a clear intent error.
- Moving inserts the Register at the front of the destination Putboard with a
  refreshed entry time. The original capture time is preserved.
- Moving into Clipboard History applies history-capacity eviction to the
  oldest-entered Register.
- Moving a Register to the Putboard it already belongs to is idempotent success.
- The result is the updated Register entity, reflecting the destination Putboard
  name and refreshed entry time.
- Success triggers the shared overlay reload and iCloud Sync projection refresh
  hooks. Validation failures and failed saves return intent errors and do not
  trigger a success refresh.

## Ordering, filters, and errors

- **Latest** means the highest `entryTime` among matching accessible Registers.
  Ties break deterministically by Putboard order (Clipboard History first, then
  custom Putboard order), then stable Register ID ascending.
- A requested Putboard is validated before reading Registers. A missing Putboard
  produces “The requested Putboard no longer exists.” A locked Putboard produces a
  clear locked-Putboard error instead of silently falling back to another Putboard.
- No matching Register is a successful no-result, not an error (Search Registers
  returns an empty list).
- Search results preserve deterministic newest-entered order: highest `entryTime`
  first, ties broken by Putboard order (Clipboard History first, then custom
  Putboard order), then stable Register ID ascending. The limit is applied after
  ordering, defaults to 10, and is capped at 50.
- Move rejects a missing Register or Putboard, a locked destination Putboard,
  and a Register owned by an inaccessible Putboard with user-facing intent
  errors; failed validation or save leaves data unchanged and runs no refresh.
- Invalid input, missing records, inaccessible Putboards, and storage failures
  surface as user-facing intent errors.

## Create text and link semantics

Both create intents use the same canonical admission path as UI and capture
mutations:

- Timestamps: capture, entry, and update timestamps all use the current time.
- Ownership: the target Putboard defaults to Clipboard History, or uses the
  chosen accessible Putboard. Missing or locked target Putboards are rejected
  with clear errors; locked Putboards cannot be created into or unlocked from
  Shortcuts/Siri.
- Sync eligibility: Text and Link Registers are sync-eligible with no local-only
  payload, and their snapshot payloads are eligible for the CloudKit projection.
- Admission: canonical `saveRegister` admission validates the Putboard and
  applies Clipboard History capacity eviction in the same save. Custom Putboards
  remain unlimited and untouched by history eviction.
- Created results: both intents return the created Register entity, including its
  kind, text/URL summary, Putboard name, and timestamps.
- Refresh: successful creation triggers the same overlay reload and sync
  projection refresh hooks as UI mutations. Validation or storage failures
  surface as intent errors and trigger no refresh; failed saves roll back without
  saving a partial Register.

The text snapshot contains one item with a `public.utf8-plain-text`
representation whose data is the UTF-8 encoding of the input text, and the
Register kind is Text even when the text looks like a URL. The link snapshot
contains one item with a `public.url` representation holding the absolute URL
string, classifies as Link, and projects plain text as the URL string.

## Entities

- **Putboard entity** — stable UUID id, name, color, and Clipboard History flag.
  Its query lists accessible Putboards in Putboard order and supports
  case- and diacritic-insensitive name matching. Display representations include
  the Putboard name and color/glyph context.
- **Register entity** — stable UUID id, kind, plain-text summary, Source app name,
  Putboard name, and capture/entry timestamps. Display representations summarize
  kind + text snippet + Putboard. Image and file Registers expose readable metadata
  such as names or “Image” but never binary payloads. String search uses the same
  case- and diacritic-insensitive substring semantics as overlay Search.

## Accessible-Putboard seam

Entity queries, Get Latest Register, Search Registers, Create Text Register,
Create Link Register, Move Register to Putboard, and future intents consume a
single shared accessible-Putboard seam (`PutboardAccessProviding`). Lock storage
and session unlock policy are never read directly by intents. Shortcuts and Siri
have no overlay unlock session, so locked Putboards and their Registers are
excluded from queries and Putboard pickers and rejected as requested or
create/move targets. Locked Putboards cannot be chosen or unlocked from Shortcuts
or Siri; unlocking remains available only in Put's overlay.

## Background launch and refresh

When a shortcut launches Put in the background, shared app services prepare
Clipboard History and the canonical store before intent work runs. Open Put queues
its presentation request until the app delegate installs the existing overlay
presentation path. Intent mutations use the same shared refresh hooks as UI
actions so the overlay reloads and the iCloud Sync projection refreshes when
enabled.

## Manual verification in Shortcuts.app and Siri

Automated tests cover the intent service, entity query logic, accessible-Putboard
exclusion, search matching/filters/limits/order, Text/Link creation snapshots and
validation, Move semantics and capacity, refresh hooks, entity output, and
background preparation. Verify the system surfaces manually on macOS:

1. Build and launch the `Put` scheme, then open **Shortcuts.app** and confirm
   **Open Put**, **Get Latest Register**, **Search Registers**,
   **Create Text Register**, **Create Link Register**, and **Move Register to
   Putboard** appear under Put with clear titles, parameter summaries, parameters,
   and result names.
2. Run **Open Put** with Put not frontmost; confirm the Putboard overlay opens.
   Run it again while open; confirm it presents/focuses through the normal overlay
   path.
3. Add **Get Latest Register** to a shortcut and run it:
   - with no filters, confirm the newest accessible Register is returned;
   - with each Kind filter, confirm the result matches that kind (and no result
     when none matches);
   - with a specific Putboard, confirm only that Putboard’s Registers are returned;
   - confirm the result summary shows kind, snippet, and Putboard name.
4. Add **Move Register to Putboard** after **Get Latest Register** so the latest
   result chains into the Move action’s Register parameter, choose an accessible
   Putboard, and run it:
   - confirm the returned entity shows the destination Putboard and refreshed
     entry time while preserving capture time;
   - confirm the Register moved out of its source Putboard and appears first in
     the destination;
   - when the overlay is open, confirm it reloads to show the move; with iCloud
     Sync enabled, confirm the projection refreshes;
   - move the same Register to the same Putboard again and confirm idempotent
     success.
5. Move a Register into Clipboard History when history is at capacity and confirm
   the oldest-entered History Register is evicted.
6. Add **Search Registers** to a shortcut and run manual checks:
   - search by text with different casing and accents (for example `resume` and
     `RÉSUMÉ`) and confirm matching Registers are returned newest-entered first;
   - search with the Kind filter and with a specific Putboard, confirming only
     matching accessible results appear;
   - set Limit to 1 and confirm one result; leave Limit unset and confirm the
     default is 10; try a large limit and confirm results are capped at 50;
   - pass a locked Putboard entity from an existing shortcut and confirm the
     action fails with the locked-Putboard error and returns no locked content.
7. Add **Create Text Register** to a shortcut and run manual checks:
   - pass text and leave Putboard unset; confirm a new Text Register appears at
     the front of Clipboard History, returns as a Register entity with kind Text
     and its summary, and the overlay reloads without restarting Put;
   - choose a custom Putboard and confirm the new Text Register lands there;
   - pass blank or whitespace-only text and confirm the action fails with the
     clear blank-text error and nothing is added to Put;
   - with a custom Putboard locked, choose an existing shortcut reference to it
     and confirm the action fails with the locked-Putboard error and saves nothing.
8. Add **Create Link Register** to a shortcut and run manual checks:
   - pass an absolute URL such as `https://example.com` with Putboard unset;
     confirm a new Link Register with kind Link appears in Clipboard History,
     returns the created Register entity, searches by its URL text, and reloads
     the overlay;
   - choose a custom Putboard and confirm the Link Register lands there;
   - pass a relative value, a `file://` URL, or blank text and confirm the action
     fails with a clear URL error and saves no Register.
9. Confirm Clipboard History capacity admission for creation: set a small
   capacity, create a Text or Link Register when History is full, and confirm the
   oldest-entered History Register is evicted while custom Putboards remain
   untouched.
10. Use stale or removed Register/Putboard references in a saved shortcut and
    confirm a clear intent error appears with no overlay/Sync success refresh.
11. Quit Put and run a shortcut containing **Get Latest Register**, **Search
    Registers**, and **Open Put** (optionally with **Move Register to Putboard**);
    confirm Put launches in the background, prepares Clipboard History, and
    completes without opening a second store or losing existing Registers.
12. In Shortcuts.app, use the Putboard pickers to confirm accessible Putboards
    appear in Putboard order with names and color/glyph context. Lock a custom
    Putboard in Put and confirm it is absent from Putboard choices, absent from
    latest/search results, rejected with a clear error if an existing shortcut
    references it, and cannot be unlocked from Shortcuts or Siri.
13. Confirm successful creations and moves trigger the same Sync projection
    refresh as UI mutations when iCloud Sync is enabled, and failed validation or
    save attempts do not refresh or save partial data.
14. Invoke the App Shortcut phrases via Siri (“Open Put”, “Get latest register
    from Put”) and confirm Siri runs them without additional setup.
15. Build and test the `Put`, `Put Copy-Only`, and `Put MAS` schemes.
