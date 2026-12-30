# Putboards

A **Putboard** is a named, colored collection of Registers. Every Register belongs to exactly one Putboard at a time (ADR-0002).

## Tabs and ordering

- Tabs appear in the Putboard overlay top bar; Clipboard History is always first.
- Each tab shows the `clipboard.fill` glyph tinted with the Putboard's color, followed by its name. The active tab sits on an adaptive translucent pill background. A Locked Putboard also shows `lock.fill` while keeping its name and color.
- Putboard color palette (fixed): red, orange, yellow, green, blue, purple, pink, gray (system colors that adapt to light and dark appearances). Clipboard History uses a neutral graphite tint.
- `+` creates a Putboard with inline name entry (default "New Putboard") and a color choice defaulting to gray; new Putboards append at the end and become active.
- Names are trimmed and cannot be blank. A blank rename restores the previous name; duplicate names are allowed because Putboard identity is stable and independent of its display name.
- Right-clicking an accessible custom tab offers Rename, Change Color, Lock Putboard, and Delete. A locked tab that is not unlocked for the session offers only Unlock Putboard… (never Rename, Change Color, Lock Putboard, or Delete); its name and color stay visible.
- Tabs drag-reorder; Clipboard History is fixed first. Reordering stays allowed while a Putboard is locked because order exposes no content, including dropping one Putboard tab onto another locked tab.
- Custom Putboards are manual and unlimited: captures never add to them and they are never evicted by history capacity.
- Registers in every Putboard are ordered newest-entered first. Entry time is distinct from the original capture timestamp shown on a card.

## Locking Putboards

- Only custom Putboards can be locked. Clipboard History cannot be locked and is always accessible.
- Lock Putboard persists the Putboard UUID device-locally with Put's other settings. Lock state is independent of canonical Putboard snapshots and never enters the CloudKit projection or changes the storage schema.
- Selecting a locked tab (or choosing Unlock Putboard…) prompts device-owner authentication with a reason that includes the Putboard's name. The system prompt uses Touch ID/biometrics when available with the Mac login password fallback; no separate Put password or Keychain item is stored.
- Successful authentication adds the Putboard to the current overlay session-unlocked set and activates it. Canceling or failing authentication leaves the previous active Putboard, search query, filtered list, scroll position, and selection unchanged.
- Locking the active Putboard immediately re-locks it, removes its session unlock, returns to Clipboard History, and resets the normal presentation state (query, preview, scroll, and selection). Locking an already accessible non-active Putboard adds it to the locked set, removes it from the session-unlocked set if present, cancels any inline rename, and hides it for future access without changing the active Putboard, search, or selection.
- While a Putboard is locked and not session-unlocked, its Registers are never loaded or displayed and it is excluded from Putboard search, Search filter choices, cross-Putboard results, cycling, Register move-target lists, and the shared accessible-Putboard query. OverlayStore exposes that single access rule (`isPutboardAccessible`, `accessiblePutboards`, `accessiblePutboardIDs`) for other read surfaces; surfaces without an overlay session never grant session unlocks. Search consumes that shared query rather than reading lock settings directly. Session unlocking makes the Putboard searchable and selectable like any accessible Putboard until overlay dismissal clears session unlocks and re-locks it.
- Rename, Change Color, Delete, moving Registers into or out of a locked Putboard, and dropping Registers onto a locked tab require session unlock first. OverlayStore rejects those management and move operations with `PutboardAccessError.inaccessiblePutboard` without mutating canonical or device-local state; `PutStore` mutations are not called. A locked tab rejects Register drops with a brief notice. After unlock in the session, normal context actions and moves work as before.
- Programmatic moves are checked atomically: moving into an inaccessible Putboard is rejected, moving out of one is rejected, and a batch containing any inaccessible source is rejected without moving any Register. Delete of a Register in an inaccessible Putboard is rejected the same way.
- If device-owner authentication is unavailable on this Mac, Lock Putboard is disabled with an explanation and selecting a locked Putboard explains that authentication is unavailable. A locked Putboard is never presented as unlocked in that state.
- Every overlay dismissal—commit, Escape, outside interaction, app deactivation, and `markDismissed`—clears all session unlocks and re-locks every locked Putboard. Opening the overlay with a locked last-viewed Putboard starts on Clipboard History without overwriting the stored last-viewed value until the user chooses a Putboard.
- Deleting a locked Putboard requires unlocking it in the current session; after unlock, the existing delete confirmation and "Registers move back to Clipboard History" behavior are unchanged. Deleting a custom Putboard removes its lock entry and any session unlock so no stale lock state remains.
- Stale or malformed device-local lock entries (including Clipboard History or UUIDs for Putboards that no longer exist) are ignored and pruned.
- **Local UI privacy lock only:** locking hides the Putboard on this Mac and excludes its contents from Put's read surfaces while locked. It is not encryption and not a cross-device access control. Sync-eligible Registers in a locked Putboard still sync to iCloud when iCloud Sync is enabled; disable iCloud Sync or keep sensitive content in Local-only Registers if you need cross-device privacy. See `settings-sync.md`.

## Manual verification for Putboard locks

Run these checks on a Mac with Touch ID (and again with password fallback only, or with Touch ID unavailable) before release:

1. Lock a custom Putboard from its tab menu; confirm the tab shows `lock.fill` with its name/color and VoiceOver identifies it as locked.
2. Select the locked tab; confirm the device-owner prompt names the Putboard. Complete Touch ID and confirm the Putboard opens for the session; repeat and cancel, and confirm the prior Putboard, search, scroll, and selection are unchanged.
3. Complete the prompt with the Mac login password after failing/canceling Touch ID; confirm the password fallback unlocks the session.
4. Close the overlay with Escape, outside click, app deactivation, and a commit; confirm each path re-locks the Putboard and reopening lands on Clipboard History when the last-viewed Putboard is locked without overwriting last-viewed.
5. Lock the active Putboard; confirm immediate return to Clipboard History with search/preview/selection reset.
6. Relaunch Put; confirm lock state persists and locked Registers never appear or load in the overlay or search.
7. Disable device-owner authentication (or use a test environment where it is unavailable); confirm Lock Putboard is disabled with an explanation and a previously locked Putboard cannot be presented as unlocked.
8. Right-click a locked tab that is not session-unlocked; confirm the context menu offers only Unlock Putboard… and no Rename, Change Color, Lock Putboard, or Delete. Drag a card onto the locked tab; confirm the drop is rejected with the "Unlock “…” to move Registers." notice and the Register stays in its source Putboard. Open a card's Move to Putboard submenu and confirm the locked Putboard is omitted.
9. Drag a locked tab onto another tab and drop another tab onto the locked tab; confirm tab reordering still works without authentication.
10. Unlock the Putboard for the session; confirm Rename, Change Color, Move to Putboard (now listing the Putboard), dropping Registers onto the tab, and Delete all work. Confirm Delete shows the existing confirmation, moves the Putboard's Registers back to Clipboard History, and removes the Putboard's lock entry.
11. Unlock a locked Putboard, switch to another Putboard so it remains session-unlocked but non-active, then choose Lock Putboard on it from its tab menu; confirm its context menu immediately returns to Unlock Putboard… only and it is no longer session-unlocked while the active Putboard and selection stay unchanged.
12. Run the sandboxed **Put MAS** build and verify the LocalAuthentication prompt presents without new entitlements, plus the **Put** and **Put Copy-Only** builds and full test suite. All three schemes must build and pass the ticket's tests.

## Delete and clear

- Deleting a custom Putboard (non-empty or empty) shows a confirmation. Its Registers move back to Clipboard History, preserving data; capacity eviction applies oldest-entered first. Deleting a Putboard deletes only the board container, not Registers.
- If the deleted Putboard was active, the overlay switches to Clipboard History.
- Deleting a locked custom Putboard requires unlocking it in the current session; deletion then follows the existing confirmation and moves Registers back to Clipboard History.
- Clear Clipboard History affects only the Clipboard History Putboard; sync behavior is defined in `clipboard-history.md`.

## Moving Registers

- A Register can be moved between Putboards but cannot exist in more than one and must always exist in one.
- Move via the card context menu ("Move to Putboard ▸" list of every other accessible Putboard) or by dragging a card onto a Putboard tab. With multiple cards selected, the context menu moves the whole ordered selection, and dragging a selected card carries the whole selected group; dragging an unselected card moves only that card. Dragging an image card also offers its exported image file to external apps and Finder, but dropping it on a Putboard tab still performs the internal move (see `content-types-and-files.md`).
- Inaccessible locked Putboards are omitted from Move to Putboard lists and reject Register drops (including multi-Register payloads) with a brief notice until session-unlocked. A drop payload sourced from an inaccessible Putboard onto an accessible tab is also rejected. Bulk move/delete into or out of a locked Putboard is rejected as a whole until session-unlocked.
- Programmatic moves into or out of an inaccessible Putboard throw `PutboardAccessError.inaccessiblePutboard` without mutation; batch moves validate every source and the destination before touching storage.
- A move removes the Register from its source Putboard and inserts it at the front of the destination with a fresh entry time. A batch move preserves the moved Registers' relative order, ignores Registers already in the destination, and applies Clipboard History capacity eviction when moving into Clipboard History.
- Capture timestamp never changes on move. Duplicate coalescing refreshes capture and entry times only for the newest Register currently in Clipboard History.
- Deleting a Register (context menu Delete, or Delete key on the selected card) deletes it globally with no confirmation; it disappears from its Putboard. With multiple cards selected, context-menu Delete and Delete/forward-Delete remove every selected Register in one atomic store operation and reconcile selection/focus with the neighbor fallback.
- Captures only modify Clipboard History; custom Putboards are never modified automatically.
- MCP `create_putboard` and `move_register` use the same Putboard naming/creation and Register move rules (including entry-time refresh, preserved capture time, Clipboard History capacity eviction, and locked-Putboard rejection through the shared access seam). See `settings-mcp.md`.

## Cycling

- Clicking a tab or using Show next/previous Putboard (⌘] / ⌘[ by default) switches the active Putboard, wrapping through all accessible Putboards including Clipboard History. Inaccessible locked Putboards are skipped until session-unlocked.
- When the overlay is closed, Show next/previous Putboard opens the overlay already showing that Putboard.
- The last viewed Putboard is remembered device-locally for the next Activate Put; first launch/manual launch defaults to Clipboard History.
- If the last viewed Putboard is locked when the overlay opens, Clipboard History is shown instead and the stored last-viewed value is left unchanged until the user chooses a Putboard.
- Switching Putboards clears search, scrolls to the start, and selects the first card.
