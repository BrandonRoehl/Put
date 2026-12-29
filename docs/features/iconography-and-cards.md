# Iconography and cards

All iconography uses SF Symbols. No custom "P" logo for now.

## Symbol mapping

| Meaning | Symbol | Notes |
| --- | --- | --- |
| Put / the app | `document.on.clipboard.fill` | Hierarchical rendering; menu bar status item, About, app references everywhere |
| Putboard | `clipboard.fill` | Tinted with the Putboard color on tabs; menus, dialogs, empty custom Putboard |
| Text Register | `text.page` | |
| Rich-text Register | `richtext.page` | Used whenever the snapshot carries a rich-text representation |
| Link Register | `link` | URL pasteboard type, or entire trimmed text is one URL |
| Image Register | `photo` | |
| Single file Register | `text.rectangle.page` | |
| Single zip file Register | `zipper.page` | `.zip` archive |
| Missing reference | `questionmark.text.page` | Overrides file icon when any referenced file is missing |
| File collection | `book.pages` | Two or more files |
| Search | `magnifyingglass` | Overlay top bar, no-results empty state |
| Add Putboard | `plus` | Overlay top bar |
| Overflow menu | `ellipsis` | Overlay top bar |
| Help | `questionmark.circle` | Settings help buttons |

Icon priority for a Register snapshot:

1. Any missing referenced file → `questionmark.text.page`.
2. Snapshot kind is files: one plain file → `text.rectangle.page`; one zip → `zipper.page`; two or more files → `book.pages`.
3. Rich text → `richtext.page`; text → `text.page`; link → `link`; image → `photo`.
4. Mixed snapshot uses the first item's kind (with file-count/missing overrides applied).

## Putboard tabs

- Each tab shows `clipboard.fill` tinted with the Putboard's color followed by its name.
- Clipboard History uses a neutral graphite tint.
- Fixed palette: red, orange, yellow, green, blue, purple, pink, gray.
- Active tab sits on the light pill background; inactive tabs are unfilled.

## Register cards

- Shape: vertical white rounded card (~220–250 pt wide in the horizontal strip).
- Header:
  - Pastel tint derived from the Source app icon's dominant color (neutral gray fallback).
  - Left: Register-kind icon + kind label ("Text", "Rich Text", "Link", "Image", "File", "Files", "Missing File") + relative capture time, in white.
  - Top right: Source app icon.
- Body templates:
  - Text → ruled-paper lines with monospaced preview.
  - Rich text → clean white body rendering attributed preview.
  - Link → clean white body showing URL text.
  - Image → thumbnail crop.
  - Files → rows of file icon + name.
  - Missing reference → warning-styled filename row with Locate… action.
  - Mixed → stacked preview of first items.
- Footer:
  - Left: Quick Paste badge (`⌘1`…`⌘9`) on first nine cards, shown only while the configured Quick Paste modifier is held.
  - Center: "N characters" (grapheme count of plain projection) for text/rich/link; "1 file"/"N files" for files; "1 image"/"N images" for images; "N items" for mixed snapshots.
  - Right: configured Plain Text Mode modifier glyph while that modifier is held; otherwise empty.
- Selection: blue focus ring around the selected card; first card selected on open.
- Hover: click affordance only, does not change selection.

## Overlay chrome

- Background: Liquid Glass, Exposé-style, bottom-anchored full-width panel with rounded top corners.
- Top bar: search icon, horizontally scrollable Putboard tab strip (edge fades when overflowing, centered when fitting), `+`, and ellipsis at right.
- Empty states:
  - Clipboard History: `document.on.clipboard.fill` + "Copy something and it will appear here."
  - Custom Putboard: `clipboard.fill` + "Move Registers here to keep them."
  - Search: `magnifyingglass` + "No matching Registers."
