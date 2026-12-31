# Iconography and cards

App branding uses the layered Register Stack Icon Composer icon and its matching titlebar template. Register, Register Bin, and control iconography uses SF Symbols.

## Symbol mapping

| Meaning | Symbol | Notes |
| --- | --- | --- |
| Put / the app | `AppIcon.icon` / `AppTitlebar` | Layered Register Stack app icon; matching vector template for the menu bar and empty state |
| Register Bin | `clipboard.fill` | Tinted with the Register Bin color on tabs; menus, dialogs, empty custom Register Bin |
| Text Register | `text.page` | |
| Rich-text Register | `richtext.page` | Used when no higher-priority Files or Link classification applies |
| Link Register | `link` | Non-file URL pasteboard type, or entire trimmed text is one absolute URL |
| Image Register | `photo` | |
| Single file Register | `text.rectangle.page` | |
| Single zip file Register | `zipper.page` | `.zip` archive |
| Missing reference | `questionmark.text.page` | Overrides file icon when any referenced file is missing |
| File collection | `book.pages` | Two or more files |
| Search | `magnifyingglass` | Overlay top bar, no-results empty state |
| Register Bin filter | `line.3.horizontal.decrease.circle` / `.fill` | Overlay Search top bar; filled with an active indicator when scoped beyond the active Register Bin |
| Plain Text Mode hint | `character.text.justify` | Card footer while the Plain Text Mode modifier is held |
| Add Register Bin | `plus` | Overlay top bar |
| Overflow menu | `ellipsis` | Overlay top bar |

Classify each item with this priority:

1. Files (including directories and packages).
2. Link; Link wins when URL and rich-text representations coexist.
3. Rich text.
4. Image.
5. Text.

For the snapshot card, any missing referenced file overrides the icon with `questionmark.text.page`. A Files kind uses `text.rectangle.page` for one plain file, `zipper.page` for one zip, and `book.pages` for two or more files. A mixed multi-item snapshot uses the first item's kind with those file-count/missing overrides applied.

## Register Bin tabs

- Each tab shows `clipboard.fill` tinted with the Register Bin color followed by its name.
- Clipboard History uses a neutral graphite tint.
- Fixed palette: red, orange, yellow, green, blue, purple, pink, gray (system colors that adapt to light and dark appearances).
- Active tab sits on an adaptive translucent pill background; inactive tabs are unfilled.

## Register cards

- Shape: vertical rounded card (~220–250 pt wide in the horizontal strip), using light paper surfaces in light mode and dark surfaces in dark mode.
- Header:
  - Pastel tint derived from the Source app icon's dominant color (neutral gray fallback).
  - Left: Register-kind icon + kind label ("Text", "Rich Text", "Link", "Image", "File", "Files", "Missing File") + relative capture time, in white.
  - Top right: Source app icon. When Search results span more than one Register Bin, a compact Register Bin context chip with the colored `clipboard.fill` glyph and truncated Register Bin name sits below it.
- Body templates:
  - Text → ruled-paper lines with monospaced preview.
  - Rich text → clean surface body rendering attributed preview.
  - Link → clean surface body showing URL text.
  - Image → thumbnail crop.
  - Files → rows of file icon + name.
  - Missing reference → warning-styled filename row with Locate… action.
  - Mixed → stacked preview of first items.
- Footer:
  - Left: Quick Paste badge (`⌘1`…`⌘9`) on first nine cards, shown only while the configured Quick Paste modifier is held.
  - Center: "N characters" (grapheme count of plain projection) for single-item text/rich/link; "1 file"/"N files" for files; "1 image"/"N images" for images; "N items" for other multi-item snapshots.
  - Right: SF Symbol `character.text.justify` while the Plain Text Mode modifier is held; hidden on Text Registers and when Always paste as Plain Text is on, otherwise empty.
- Selection: accent-purple selection border and translucent fill (`AccentColor`, with light and dark variants) on every selected card; the focused card adds a thicker ring and outer focus halo so the Enter/Quick Paste target is distinct. The first card is selected on open. Accessibility exposes selected state with the selected trait and focused state through the accessibility value.
- Hover: click affordance only, does not change selection.

## Overlay chrome

- Background: Liquid Glass, Exposé-style, bottom-anchored full-width panel with rounded top corners.
- Top bar: search icon, expanded search field with Register Bin filter button, horizontally scrollable Register Bin tab strip (edge fades when overflowing, centered when fitting), `+`, and ellipsis at right.
- Empty states:
  - Clipboard History: `AppTitlebar` + "Copy something and it will appear here."
  - Custom Register Bin: `clipboard.fill` + "Move Registers here to keep them."
  - Search: `magnifyingglass` + "No matching Registers."
