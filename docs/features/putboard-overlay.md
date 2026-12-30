# Putboard overlay

The **Putboard overlay** is the borderless panel opened by Activate Put, the menu bar icon, or a manual app launch.

## Presentation

- Bottom-anchored, full-width, non-activating panel on the screen containing the mouse, above other apps and the Dock on the active Space.
- Background uses Liquid Glass (Exposé-style); rounded top corners; fixed height `clamp(screenHeight / 3, 300, 420)` pt.
- The previously active app stays frontmost/focused; the overlay becomes key for keyboard input without activating Put in the Dock (Put is a menu-bar agent, no Dock icon).
- Appears with fade/slide; slide is suppressed when Reduce Motion is enabled.
- Esc, Activate Put, the menu bar icon, manual app reopen, or any mouse-down outside the overlay panel and its Register preview popover dismisses it. Outside mouse-downs include other apps, the desktop, Dock, Put's own Settings/About windows, and Put's menus; drags beginning outside count because they start with a mouse-down. Scrolling, hovering, and keyboard input do not dismiss an open overlay.
- Pressing the menu-bar icon's left button while open closes the overlay once; right-click/control-click dismisses it and shows the app menu. Manual reopen follows the overlay toggle: it opens a closed overlay without taking focus and closes an overlay that was open when the app was clicked.
- Closing resets search, clears selection, resets scroll, and clears every session unlock so all locked Putboards re-lock. Reopening shows the last viewed Putboard, scrolled to the left with the first card selected; if that Putboard is locked, Clipboard History opens instead without overwriting the stored last-viewed value until the user chooses a Putboard.
- Selection outline: accent-purple focus ring (`AccentColor`, with light and dark variants) around the selected card.
- Overlay chrome uses adaptive primary/secondary text styles with vibrancy over Liquid Glass.

## Top bar

- Center cluster: search icon (`magnifyingglass`), Putboard tab strip, `+` button.
- Right: ellipsis (`ellipsis`) button opening the app menu (Preferences…, About Put, Help ▸, Quit Put).
- Tabs are horizontally scrollable with edge fades when overflowing; centered when they fit.
- Locked Putboard tabs keep their name and color and show `lock.fill`; VoiceOver identifies the locked state. Selecting a locked tab prompts device-owner authentication and activates it only on success; cancel/failure leaves the prior Putboard, search query, filtered list, scroll, and selection unchanged. A locked tab's context menu offers Unlock Putboard…; accessible custom tabs offer Lock Putboard. Locking the active Putboard immediately returns to Clipboard History and resets normal presentation state.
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
- Selection: first card selected on open; left/right arrows move selection and scroll into view; hover shows only click affordance and does not move selection; Enter commits selection; single click commits the clicked card.
- Quick Paste: ⌘1…⌘9 (or configured modifier) commits the matching card immediately while the overlay is open, even if search is focused; combines with the Plain Text Mode modifier.

## Register preview

- Space opens a full-detail preview popover anchored above the selected Register card, with the arrow pointing down at the card. Space again closes it.
- Fixed shortcut; no Settings row. Bare Space only; Space with modifiers does nothing new. Search and Putboard rename fields still receive Space as typed text.
- Overlay stays open underneath. Esc closes preview only; the next Esc runs the normal overlay dismissal.
- Arrows, Return, and Delete close the preview first, then perform their normal overlay action (move selection, commit, delete).
- Preview counts as inside Put for clicks. Clicking inside keeps it open; clicking another card closes preview and commits that card; clicking outside the overlay and preview dismisses both. Dismissing or changing selection closes preview.
- Popover width 640pt, height up to about 70% of screen, scrollable when content overflows. Header shows Register kind, Source app, and capture time.
- Content: full text and rich text (wrapping, selectable), full link URL, whole image scaled to fit without cropping, all file names (selectable) with missing-file Locate actions, and all mixed items in order. ⌘C on selected text copies normally and can enter Clipboard History as a new Register. No network fetch for link previews.

## Search

- Scope: current Putboard only; live, case- and diacritic-insensitive substring match. A Putboard that is locked and not session-unlocked is inaccessible: its Registers are never loaded or searched until authentication succeeds, and it is excluded from Putboard navigation and filtering.
- Searched fields: Register plain/rich-text content, link URLs, referenced and copied file display names, Source app name. No OCR for images.
- Search only filters the visible Registers; it never changes selection, scroll, or stored Registers. Filtered Registers keep order and Quick Paste slots renumber 1–9 over the filtered list.
- While the search field is focused, text editing keys (characters, backspace/delete, arrows, Return, and standard edit shortcuts) go to the field; Register navigation, deletion, and commit shortcuts are inactive. ⌘F and Quick Paste shortcuts remain active, except Quick Paste modifiers that produce typed characters (Shift/Option without Command/Control) are left to the field.
- Exiting search (clicking the search icon again or pressing Esc) clears the query and restores the unsearched view with its prior selection and scroll. Esc exits search first; next Esc closes the overlay. Closing clears search.
- Switching Putboard clears the query and resets to the first Register of the new Putboard.

## Empty states

- Empty Clipboard History: `AppTitlebar` + "Copy something and it will appear here."
- Empty custom Putboard: `clipboard.fill` + "Move Registers here to keep them."
- No search results: `magnifyingglass` + "No matching Registers."
