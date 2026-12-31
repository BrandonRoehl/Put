# Register Bin overlay

The **Register Bin overlay** is the borderless panel opened by Activate Put, the menu bar icon, or a manual app launch.

## Presentation

- Bottom-anchored, full-width, non-activating panel on the screen containing the mouse, above other apps and the Dock on the active Space.
- Background uses Liquid Glass (Exposé-style); rounded top corners; fixed height `clamp(screenHeight / 3, 300, 420)` pt.
- The previously active app stays frontmost/focused; the overlay becomes key for keyboard input without activating Put in the Dock (Put is a menu-bar agent, no Dock icon).
- Appears with fade/slide; slide is suppressed when Reduce Motion is enabled.
- Escape dismisses the overlay even after switching apps. A preview, rename, Search, menu, confirmation sheet or authentication prompt handles Escape first. Activate Put, the menu-bar icon and manual app reopen toggle the overlay.
- Mouse-down outside Put dismisses the overlay, including in an already active app, on the desktop or Dock, or at the start of an outside drag. While unlocking a Register Bin, outside clicks are ignored so that the authentication prompt can receive them. App activation, scrolling, hovering and clicks in Put windows leave the overlay open.
- Opening Preferences closes the overlay before showing Settings. Activate Put can reopen or close the overlay while Settings stays open. Other Put windows keep their own keyboard input.
- Pressing the menu-bar icon's left button while open closes the overlay once; right-click/control-click shows the app menu. Manual reopen follows the overlay toggle: it opens a closed overlay without taking focus and closes an overlay that was open when the app was clicked.
- Closing resets search, clears selection, resets scroll, and clears every session unlock so all locked Register Bins re-lock. Reopening shows the last viewed Register Bin, scrolled to the left with the first card selected; if that Register Bin is locked, Clipboard History opens instead without overwriting the stored last-viewed value until the user chooses a Register Bin.
- Selection treatment: selected cards use the accent-purple selection border and translucent fill (`AccentColor`, with light and dark variants); the focused card has a thicker accent ring plus outer focus halo so the commit target stays distinct.
- Overlay chrome uses adaptive primary/secondary text styles with vibrancy over Liquid Glass.

## Top bar

- Center cluster: search icon (`magnifyingglass`), Register Bin tab strip, `+` button.
- Right: ellipsis (`ellipsis`) button opening the app menu (Preferences…, About Put, Help ▸, Quit Put).
- Tabs are horizontally scrollable with edge fades when overflowing; centered when they fit.
- Locked Register Bin tabs keep their name and color and show `lock.fill`; VoiceOver identifies the locked state. Selecting a locked tab prompts device-owner authentication and activates it only on success; cancel/failure leaves the prior Register Bin, search query, filtered list, scroll, and selection unchanged. An inaccessible tab's context menu offers only Unlock Register Bin… (no Rename, Change Color, Lock Register Bin, or Delete), and dropping Registers onto it is rejected with a brief notice; accessible custom tabs offer Rename, Change Color, Lock Register Bin, and Delete. Dragging tabs to reorder remains allowed while locked. Locking the active Register Bin immediately returns to Clipboard History and resets normal presentation state; locking a session-unlocked non-active Register Bin clears its session unlock without changing the active Register Bin.
- Clicking search icon or pressing ⌘F expands/focuses the search field in the top bar. While expanded, a filter button sits beside the search field.

## Cards

- Horizontal strip of Register cards with the next card peeking at the right edge.
- Header: Source app tint (pastel from the Source app icon's dominant color, neutral gray fallback), Register-kind icon + kind label + relative capture time on the left; Source app icon at top right. White text.
- Body template by Register kind:
  - Text: ruled-paper body with monospaced preview.
  - Rich text: clean surface body rendering the attributed preview.
  - Link: clean surface body showing the URL text.
  - Image: thumbnail crop.
  - Files: filename rows with file icons.
  - Missing reference: filename row with warning styling.
  - Mixed snapshot: stacked preview of the first few items.
- Register Bin context chip: shown in the header only when Search results span more than one Register Bin. It shows the Register Bin's colored `clipboard.fill` glyph and truncated name; single-Register Bin results and normal unsearched cards do not show it. The card accessibility label includes the Register Bin name when the chip is shown.
- Footer:
  - Left: Quick Paste badge (`⌘1`…`⌘9`) on the first nine cards, visible only while the Quick Paste modifier is held.
  - Center: `N characters` for single-item text/rich text/link (grapheme count of the plain projection), `1 file`/`N files` for files (zips count as files), `1 image`/`N images` for images, `N items` for other multi-item snapshots.
  - Right: SF Symbol `character.text.justify` visible only while the Plain Text Mode modifier is held; hidden on Text Registers and when Always paste as Plain Text is on, otherwise empty.
  - Modifier hints update live for currently held modifiers even while another app stays frontmost, including modifiers already held when the overlay opens; they appear and disappear immediately.
- Selection: first card selected on open. Exactly one Register is focused for Enter, Quick Paste/preview targeting, and the distinct focus emphasis; every selected Register shows the selection treatment.
  - Plain click selects and focuses only the clicked card. Double-click commits the clicked card.
  - Command-click toggles a visible card in or out of the selection without committing, moving focus to a newly selected card; removing the focused card picks another selected card in visible order or clears the selection.
  - Shift-click selects the contiguous range in current visible order from the selection anchor to the clicked card, setting focus to the clicked card and keeping the anchor across consecutive Shift actions.
  - Left/Right arrows move focus and collapse the selection to a single Register, and Shift-Left/Right extends or shrinks the range from the anchor. Focus changes scroll only as far as needed to fit the Focused Register within the 20-point inset on each side. Opening the overlay and resetting Search show the first Register with the same leading inset as manually scrolling to the start.
  - Hover shows only click affordance and does not move selection; Enter and ⌘C commit the focused Register; modifier state is read from the current mouse event flags.
  - Reload preserves selected IDs that still exist and reconciles a deleted/moved focused Register using the existing neighbor/first-visible fallback; a new capture never adds itself to the selection. Dismissal, Register Bin switches, and search resets clear multi-selection; query or filter changes collapse any extra selected cards and select the first visible result.
  - Right-click on an unselected card selects only that card before showing its menu; right-click on a selected card preserves the whole selection. A single selected card keeps the existing Move to Register Bin and Delete menu labels and actions. With multiple selected cards, Move to Register Bin moves the whole ordered selection to the chosen accessible Register Bin, and Delete removes every selected Register in one atomic store operation with no confirmation dialog. Delete key/forward-Delete deletes the whole selection the same way; successful move/delete reconciles selection and focus using the visible neighbor fallback. Locked Register Bin access checks apply to the whole bulk move/delete so no partial change occurs.
  - Dragging a selected card carries every selected Register ID in visible order with the `.registers` drag payload, and dropping on a Register Bin tab moves the group with the existing multi-Register move semantics. Dragging an unselected card carries only that card with the `.register` payload and leaves the existing selection untouched. Tab drag-reorder payloads keep working.
  - Accessibility exposes selected state with the selected trait and focused state through the card's accessibility value.
- Quick Paste: ⌘1…⌘9 (or configured modifier) commits the matching card immediately while the overlay is open, even if search is focused; combines with the Plain Text Mode modifier. Quick Paste, Enter, ⌘C, and Plain Text modifier still target only their single intended Register even when several cards are selected.
- Dragging an image card exposes its deterministic exported image file to Finder and other file-accepting apps while retaining the internal Put drag payload for Register Bin tab drops; non-image card drag behavior is unchanged (details and manual checks in `content-types-and-files.md`).

## Register preview

- Space opens a full-detail preview popover anchored above the selected Register card, with the arrow pointing down at the card. Space again closes it.
- Fixed shortcut; no Settings row. Bare Space only; Space with modifiers does nothing new. Search and Register Bin rename fields still receive Space as typed text.
- Overlay stays open underneath. Esc closes preview only; the next Esc runs the normal overlay dismissal.
- Arrows, Return, and Delete close the preview first, then perform their normal overlay action (move selection, commit, delete).
- Preview counts as inside Put for clicks. Clicking inside keeps it open; clicking another card closes preview and selects that card; double-clicking commits it; clicking outside Put dismisses both. Dismissing or changing selection closes preview.
- Popover width 640pt, height up to about 70% of screen, scrollable when content overflows. Header shows Register kind, Source app, and capture time.
- Content: full text and rich text (wrapping, selectable), full link URL, whole image scaled to fit without cropping, all file names (selectable) with missing-file Locate actions, and all mixed items in order. ⌘C copies the selected text to the system clipboard. Clipboard monitoring can capture it as a new Register while the preview and overlay stay open. No network fetch for link previews.

## Search

- Scope: defaults to the active Register Bin only; live, case- and diacritic-insensitive substring match through the storage-driven `localizedStandardContains` searchable-text predicate over lightweight summary identities. A Register Bin that is locked and not session-unlocked is inaccessible: its Registers are never loaded or searched until authentication succeeds, and it is excluded from Register Bin navigation and filtering. Search reads Register Bin scope only through the shared accessible-Register Bin query and never reads device-local lock storage directly. Unlocking a locked Register Bin for the current overlay session makes it a normal filter choice and cross-Register Bin search target; dismissing the overlay clears session unlocks and excludes it again.
- Search filter popover: the filter button beside the expanded search field opens a popover with grouped checkbox sections for Register Bins, Register kinds, and Source apps, plus a Capture date preset picker and Reset. The button shows an active-filter count badge when any filter differs from the active-Register Bin default and exposes the active filter summary to VoiceOver. The popover is keyboard-operable, fits the narrow top bar, and does not push the Register Bin tabs into overflow.
- Register Bin filter: lists accessible Register Bins in Register Bin order with their color glyphs and accessible checkboxes. The active Register Bin is selected by default; at least one Register Bin always remains selected. Register Bins that are not accessible through the shared access seam, including locked Register Bins without a session unlock, are excluded from filter choices and results.
- Kind filter: multi-select over Text, Rich Text, Link, Image, and Files. None selected means all kinds.
- Source app filter: lists distinct Source apps from the searchable Registers in the selected Register Bin scope using display names. Matching uses the Source app bundle identifier when present, otherwise a stable fallback derived from the display name. None selected means all Source apps; Registers without a Source app do not match an active Source app filter. Options load once per Register Bin scope, not per keystroke.
- Capture date filter: Any Time (default), Today, Last 7 Days, or Last 30 Days using the current calendar and local day boundaries. Registers without a capture time do not match a non-Any preset. Custom ranges are not included.
- Combinations: all active filter groups combine with each other, with the query, and with the selected Register Bin scope. Empty filter groups are inert. A query with no matching Registers uses the existing no-results state.
- Multiple Register Bins: selected Register Bins are searched together in one storage query, not one fetch per Register Bin. A Register Bin selection change reloads the search scope once. Filtered queries remain storage-driven over lightweight rows and reuse the canonical `searchableText` match; filter groups never issue per-Register or per-keystroke fan-out fetches.
- Ordering: a single selected Register Bin keeps that Register Bin's newest-entered order. Results spanning multiple selected Register Bins sort by `entryTime` descending, then Register Bin order, then stable Register ID. Filter groups do not alter ordering. Stored Register Bin order is unchanged.
- Context: when results span more than one Register Bin, every result card shows the Register Bin context chip and its accessibility label includes the Register Bin name. Results from a single Register Bin show no chip, even if other Register Bins are selected but have no matching Registers.
- Empty query: the selected Register Bin scope and field filters apply without text matching. With default filters, the overlay shows the active Register Bin's normal list. Search filters are session state and are never persisted.
- Query/filter changes: changing the query or any filter selects the first visible result and scrolls to the start, or clears selection when there are no matches. Quick Paste slots renumber 1–9 over the filtered visible results. No matches uses the existing no-results empty state.
- Searched fields: Register plain/rich-text content, link URLs, referenced and copied file display names, Source app name. No OCR for images.
- Search only filters the visible Registers; it never changes stored Registers. Changing the query or filter collapses any extra multi-selection to the focused Register and selects the first visible result (or clears selection when none). Filtered Registers keep order and Quick Paste slots renumber 1–9 over the filtered list.
- While the search field is focused, text editing keys (characters, backspace/delete, arrows, Return, and standard edit shortcuts) go to the field; Register navigation, deletion, and commit shortcuts are inactive. ⌘F and Quick Paste shortcuts remain active, except Quick Paste modifiers that produce typed characters (Shift/Option without Command/Control) are left to the field. While the Register Bin filter popover is open, its checkboxes and Reset remain keyboard-operable.
- Resets: the clear (×) button appears only when the query has text. Like deleting the text, it keeps Search open with the selected filters applied. Reset in the popover clears all filters and restores the active Register Bin scope while keeping Search open and preserving the query. Collapsing Search or pressing Esc exits Search and restores the unsearched view with its prior focused selection. The next Esc closes the overlay. Dismissing the overlay or switching the active Register Bin clears the query and resets filters to the active Register Bin default.
- Switching Register Bin clears the query/filter state and resets to the first Register of the new Register Bin.

## Empty states

- Empty Clipboard History: `AppTitlebar` + "Copy something and it will appear here."
- Empty custom Register Bin: `clipboard.fill` + "Move Registers here to keep them."
- No search results: `magnifyingglass` + "No matching Registers."

## Manual verification (Search filters)

Check these interactions on a real macOS session after building the app:

- **Filter popover:** Expand Search and verify the filter button appears beside the search field and opens a popover in the narrow top bar without pushing the Register Bin tabs into overflow. Confirm the grouped Register Bins, Kinds, Source apps, and Capture date sections are visible and keyboard-operable: accessible Register Bins appear in Register Bin order with their color glyphs and accessible checkboxes, the active Register Bin is selected by default, unchecking the last selected Register Bin leaves it selected, Kinds offer Text/Rich Text/Link/Image/Files with none meaning all, Source apps list distinct display names from the selected scope, and Capture date offers Any Time/Today/Last 7 Days/Last 30 Days. Confirm the filter button shows an active count badge when any group differs from default.
- **Field filters:** With the field empty, select only Link and confirm only links remain. Add a Source app and confirm missing-Source-app Registers drop out and bundle/fallback matching works. Set Today and confirm local-midnight boundary inclusion/exclusion and that missing capture times drop out. Combine all groups with a query and across two Register Bins and confirm the count badge reflects each active group. Delete the query with Backspace and confirm all selected filters still apply.
- **Scope and ordering:** Search with the default active-Register Bin scope and confirm existing results/order are unchanged and no Register Bin chip appears. Select another Register Bin and confirm results include both selected Register Bins ordered by `entryTime` descending, then Register Bin order, then stable ID; each cross-Register Bin card shows the colored Register Bin chip with truncated name and its VoiceOver label includes the Register Bin name. Add kind, Source app, and date filters and confirm ordering and chips remain unchanged. Select multiple Register Bins whose only matches are on one Register Bin and confirm no chip appears.
- **Keyboard and accessibility:** Operate the popover checkboxes, date picker, and Reset with keyboard navigation only and confirm Space/arrow keys do not trigger card preview/navigation. With VoiceOver enabled, confirm the filter button announces its active state and filter count/summary, each checkbox announces its Register Bin/kind/Source app label and group heading, the date picker announces the selected preset, and cross-Register Bin cards announce their Register Bin name.
- **Selection/scroll/Quick Paste:** Type `a`, then `ab`, then clear the query and confirm each query/filter change selects the first visible result (or clears selection when no matches), scrolls to the start, and Quick Paste badges/digits (`⌘1…9`) commit the visible filtered result. Confirm the no-results empty state appears for a nonmatching query.
- **Resets and empty query:** With text and filters active, click ×. Confirm Search stays open, filters still apply, and × disappears. Enter another query and click Reset. Confirm Search stays open with the query intact, only the active Register Bin selected, and no other filters. Reset should now be disabled. Collapsing Search, pressing Esc, dismissing/reopening the overlay, and switching the active Register Bin also reset Search to its defaults. Confirm a locked Register Bin is absent from Register Bin and Source app choices until session unlock.

## Manual verification (multi-selection)

Check these interactions on a real macOS session after building the app:

- **Mouse:** With several cards visible, Command-click cards to add/remove them without committing; spot that the newly selected card gets focus and that removing the focused card moves focus. Shift-click a distant card and verify the whole contiguous visible range is selected; Shift-click again to shrink or flip the range. Plain-click a card and verify it becomes the only selected and focused card; double-click it and verify it commits and the overlay dismisses. Hold the Plain Text Mode modifier and double-click/quick-paste to verify only the single target commits with plain text.
- **Keyboard:** Press Shift-Right/Shift-Left repeatedly and verify the range grows/shrinks from the anchor while focus moves; press plain Left/Right and verify selection collapses to the single moved card. With several selected, press Enter or ⌘C and verify only the focused card commits; press Quick Paste digits and verify only the matching card commits. Hold Space and verify preview anchors on the focused card only. Reload by capturing a new copy and verify selected cards stay selected and the new card is not selected.
- **VoiceOver:** Enable VoiceOver and move through cards with VO navigation; selected cards announce the selected state/trait, the focused card announces "Focused", and unselected cards announce neither. Verify search query changes/reopening the overlay reset multi-selection and announcements remain clear.
- **Contexts:** Verify Register Bin switch and Esc dismissal clear multi-selection, search query changes collapse to the focused card, and empty/search-empty Register Bins leave no focused or selected card.
- **Context menu:** With several cards selected, right-click a selected card and verify the whole selection stays selected and Move to Register Bin/Delete operate on every selected card; right-click an unselected card and verify only that card becomes selected before its single-selection menu appears. Confirm there is no extra confirmation dialog for single or bulk Delete.
- **Delete key:** Select multiple cards (including a range with Shift-click or Shift-arrows), press Delete/forward-Delete, and verify every selected Register disappears in one step and focus/selection move to the visible neighbor fallback. Confirm Delete while search text is focused still edits the search field instead.
- **Drag:** Select multiple cards, drag one selected card to another Register Bin tab, and verify the group moves in visible order with entry times refreshed and capture times preserved. Drag an unselected card while another selection exists and verify only that card moves and the existing selection is unaffected. Drag a custom Register Bin tab to reorder and verify tab reordering still works.
- **Bulk move/delete outcomes:** Move a multi-selection into Clipboard History with history capacity smaller than the resulting count and verify oldest-entered Registers are evicted; verify failed bulk deletion (deterministic injected failure in tests, or simulated save failure in development) leaves both selection and Registers intact for retry.
