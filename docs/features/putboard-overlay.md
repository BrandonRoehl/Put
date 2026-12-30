# Putboard overlay

The **Putboard overlay** is the borderless panel opened by Activate Put, the menu bar icon, or a manual app launch.

## Presentation

- Bottom-anchored, full-width, non-activating panel on the screen containing the mouse, above other apps and the Dock on the active Space.
- Background uses Liquid Glass (Exposé-style); rounded top corners; fixed height `clamp(screenHeight / 3, 300, 420)` pt.
- The previously active app stays frontmost/focused; the overlay becomes key for keyboard input without activating Put in the Dock (Put is a menu-bar agent, no Dock icon).
- Appears with fade/slide; slide is suppressed when Reduce Motion is enabled.
- Esc, Activate Put, the menu bar icon, manual app reopen, or any mouse-down outside the overlay panel and its Register preview popover dismisses it. Outside mouse-downs include other apps, the desktop, Dock, Put's own Settings/About windows, and Put's menus; drags beginning outside count because they start with a mouse-down. Scrolling, hovering, and keyboard input do not dismiss an open overlay.
- Pressing the menu-bar icon's left button while open closes the overlay once; right-click/control-click dismisses it and shows the app menu. Manual reopen follows the overlay toggle: it opens a closed overlay without taking focus and closes an overlay that was open when the app was clicked.
- Closing resets search, clears selection, and resets scroll. Reopening shows the last viewed Putboard, scrolled to the left with the first card selected.
- Selection treatment: selected cards use the accent-purple selection border and translucent fill (`AccentColor`, with light and dark variants); the focused card has a thicker accent ring plus outer focus halo so the commit target stays distinct.
- Overlay chrome uses adaptive primary/secondary text styles with vibrancy over Liquid Glass.

## Top bar

- Center cluster: search icon (`magnifyingglass`), Putboard tab strip, `+` button.
- Right: ellipsis (`ellipsis`) button opening the app menu (Preferences…, About Put, Help ▸, Quit Put).
- Tabs are horizontally scrollable with edge fades when overflowing; centered when they fit.
- Clicking search icon or pressing ⌘F expands/focuses the search field in the top bar.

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
- Footer:
  - Left: Quick Paste badge (`⌘1`…`⌘9`) on the first nine cards, visible only while the Quick Paste modifier is held.
  - Center: `N characters` for single-item text/rich text/link (grapheme count of the plain projection), `1 file`/`N files` for files (zips count as files), `1 image`/`N images` for images, `N items` for other multi-item snapshots.
  - Right: Plain Text Mode modifier glyph (e.g. `⇧`) visible only while that modifier is held; otherwise empty.
  - Modifier hints update live for currently held modifiers even while another app stays frontmost, including modifiers already held when the overlay opens; they appear and disappear immediately.
- Selection: first card selected on open. Exactly one Register is focused for Enter, Quick Paste/preview targeting, and the distinct focus emphasis; every selected Register shows the selection treatment.
  - Plain click commits the clicked card immediately, as before.
  - Command-click toggles a visible card in or out of the selection without committing, moving focus to a newly selected card; removing the focused card picks another selected card in visible order or clears the selection.
  - Shift-click selects the contiguous range in current visible order from the selection anchor to the clicked card, setting focus to the clicked card and keeping the anchor across consecutive Shift actions.
  - Left/Right arrows move focus and collapse the selection to a single Register, scrolling it into view; Shift-Left/Right extends or shrinks the range from the anchor.
  - Hover shows only click affordance and does not move selection; Enter commits the focused Register; modifier state is read from the current mouse event flags.
  - Reload preserves selected IDs that still exist and reconciles a deleted/moved focused Register using the existing neighbor/first-visible fallback; a new capture never adds itself to the selection. Dismissal, Putboard switches, and search resets clear multi-selection; search query changes keep the focused Register under the existing rules while collapsing extra selected cards to that focus.
  - Right-click on an unselected card selects only that card before showing its menu; right-click on a selected card preserves the whole selection. A single selected card keeps the existing Move to Putboard and Delete menu labels and actions. With multiple selected cards, Move to Putboard moves the whole ordered selection to the chosen Putboard, and Delete removes every selected Register in one atomic store operation with no confirmation dialog. Delete key/forward-Delete deletes the whole selection the same way; successful move/delete reconciles selection and focus using the visible neighbor fallback.
  - Dragging a selected card carries every selected Register ID in visible order with the `.registers` drag payload, and dropping on a Putboard tab moves the group with the existing multi-Register move semantics. Dragging an unselected card carries only that card with the `.register` payload and leaves the existing selection untouched. Tab drag-reorder payloads keep working.
  - Accessibility exposes selected state with the selected trait and focused state through the card's accessibility value.
- Quick Paste: ⌘1…⌘9 (or configured modifier) commits the matching card immediately while the overlay is open, even if search is focused; combines with the Plain Text Mode modifier. Quick Paste, Enter, and Plain Text modifier still target only their single intended Register even when several cards are selected.

## Register preview

- Space opens a full-detail preview popover anchored above the selected Register card, with the arrow pointing down at the card. Space again closes it.
- Fixed shortcut; no Settings row. Bare Space only; Space with modifiers does nothing new. Search and Putboard rename fields still receive Space as typed text.
- Overlay stays open underneath. Esc closes preview only; the next Esc runs the normal overlay dismissal.
- Arrows, Return, and Delete close the preview first, then perform their normal overlay action (move selection, commit, delete).
- Preview counts as inside Put for clicks. Clicking inside keeps it open; clicking another card closes preview and commits that card; clicking outside the overlay and preview dismisses both. Dismissing or changing selection closes preview.
- Popover width 640pt, height up to about 70% of screen, scrollable when content overflows. Header shows Register kind, Source app, and capture time.
- Content: full text and rich text (wrapping, selectable), full link URL, whole image scaled to fit without cropping, all file names (selectable) with missing-file Locate actions, and all mixed items in order. ⌘C on selected text copies normally and can enter Clipboard History as a new Register. No network fetch for link previews.

## Search

- Scope: current Putboard only; live, case- and diacritic-insensitive substring match.
- Searched fields: Register plain/rich-text content, link URLs, referenced and copied file display names, Source app name. No OCR for images.
- Search only filters the visible Registers; it never changes scroll or stored Registers. The focused Register follows the existing search rules (preserved while hidden and restored when visible again), and changing the query collapses any extra multi-selection to that focused Register so stale selected cards do not carry into another search context. Filtered Registers keep order and Quick Paste slots renumber 1–9 over the filtered list.
- While the search field is focused, text editing keys (characters, backspace/delete, arrows, Return, and standard edit shortcuts) go to the field; Register navigation, deletion, and commit shortcuts are inactive. ⌘F and Quick Paste shortcuts remain active, except Quick Paste modifiers that produce typed characters (Shift/Option without Command/Control) are left to the field.
- Exiting search (clicking the search icon again or pressing Esc) clears the query and restores the unsearched view with its prior selection and scroll. Esc exits search first; next Esc closes the overlay. Closing clears search.
- Switching Putboard clears the query and resets to the first Register of the new Putboard.

## Empty states

- Empty Clipboard History: `AppTitlebar` + "Copy something and it will appear here."
- Empty custom Putboard: `clipboard.fill` + "Move Registers here to keep them."
- No search results: `magnifyingglass` + "No matching Registers."

## Manual verification (multi-selection)

Check these interactions on a real macOS session after building the app:

- **Mouse:** With several cards visible, Command-click cards to add/remove them without committing; spot that the newly selected card gets focus and that removing the focused card moves focus. Shift-click a distant card and verify the whole contiguous visible range is selected; Shift-click again to shrink or flip the range. Plain-click a card and verify only that card commits and the overlay dismisses. Hold the Plain Text Mode modifier and click/quick-paste to verify only the single target commits with plain text.
- **Keyboard:** Press Shift-Right/Shift-Left repeatedly and verify the range grows/shrinks from the anchor while focus moves; press plain Left/Right and verify selection collapses to the single moved card. With several selected, press Enter and verify only the focused card commits; press Quick Paste digits and verify only the matching card commits. Hold Space and verify preview anchors on the focused card only. Reload by capturing a new copy and verify selected cards stay selected and the new card is not selected.
- **VoiceOver:** Enable VoiceOver and move through cards with VO navigation; selected cards announce the selected state/trait, the focused card announces "Focused", and unselected cards announce neither. Verify search query changes/reopening the overlay reset multi-selection and announcements remain clear.
- **Contexts:** Verify Putboard switch and Esc dismissal clear multi-selection, search query changes collapse to the focused card, and empty/search-empty Putboards leave no focused or selected card.
- **Context menu:** With several cards selected, right-click a selected card and verify the whole selection stays selected and Move to Putboard/Delete operate on every selected card; right-click an unselected card and verify only that card becomes selected before its single-selection menu appears. Confirm there is no extra confirmation dialog for single or bulk Delete.
- **Delete key:** Select multiple cards (including a range with Shift-click or Shift-arrows), press Delete/forward-Delete, and verify every selected Register disappears in one step and focus/selection move to the visible neighbor fallback. Confirm Delete while search text is focused still edits the search field instead.
- **Drag:** Select multiple cards, drag one selected card to another Putboard tab, and verify the group moves in visible order with entry times refreshed and capture times preserved. Drag an unselected card while another selection exists and verify only that card moves and the existing selection is unaffected. Drag a custom Putboard tab to reorder and verify tab reordering still works.
- **Bulk move/delete outcomes:** Move a multi-selection into Clipboard History with history capacity smaller than the resulting count and verify oldest-entered Registers are evicted; verify failed bulk deletion (deterministic injected failure in tests, or simulated save failure in development) leaves both selection and Registers intact for retry.
