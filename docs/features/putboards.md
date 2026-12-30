# Putboards

A **Putboard** is a named, colored collection of Registers. Every Register belongs to exactly one Putboard at a time (ADR-0002).

## Tabs and ordering

- Tabs appear in the Putboard overlay top bar; Clipboard History is always first.
- Each tab shows the `clipboard.fill` glyph tinted with the Putboard's color, followed by its name. The active tab sits on an adaptive translucent pill background.
- Putboard color palette (fixed): red, orange, yellow, green, blue, purple, pink, gray (system colors that adapt to light and dark appearances). Clipboard History uses a neutral graphite tint.
- `+` creates a Putboard with inline name entry (default "New Putboard") and a color choice defaulting to gray; new Putboards append at the end and become active.
- Names are trimmed and cannot be blank. A blank rename restores the previous name; duplicate names are allowed because Putboard identity is stable and independent of its display name.
- Right-clicking a custom tab offers Rename, Change Color, and Delete. Tabs drag-reorder; Clipboard History is fixed first.
- Custom Putboards are manual and unlimited: captures never add to them and they are never evicted by history capacity.
- Registers in every Putboard are ordered newest-entered first. Entry time is distinct from the original capture timestamp shown on a card.

## Delete and clear

- Deleting a custom Putboard (non-empty or empty) shows a confirmation. Its Registers move back to Clipboard History, preserving data; capacity eviction applies oldest-entered first. Deleting a Putboard deletes only the board container, not Registers.
- If the deleted Putboard was active, the overlay switches to Clipboard History.
- Clear Clipboard History affects only the Clipboard History Putboard; sync behavior is defined in `clipboard-history.md`.

## Moving Registers

- A Register can be moved between Putboards but cannot exist in more than one and must always exist in one.
- Move via the card context menu ("Move to Putboard ▸" list of every other Putboard) or by dragging a card onto a Putboard tab. Dragging an image card also offers its exported image file to external apps and Finder, but dropping it on a Putboard tab still performs the internal move (see `content-types-and-files.md`).
- A move removes the Register from its source Putboard and inserts it at the front of the destination with a fresh entry time. A batch move preserves the moved Registers' relative order.
- Capture timestamp never changes on move. Duplicate coalescing refreshes capture and entry times only for the newest Register currently in Clipboard History.
- Deleting a single Register (context menu Delete, or Delete key on the selected card) deletes it globally with no confirmation; it disappears from its Putboard.
- Captures only modify Clipboard History; custom Putboards are never modified automatically.

## Cycling

- Clicking a tab or using Show next/previous Putboard (⌘] / ⌘[ by default) switches the active Putboard, wrapping through all Putboards including Clipboard History.
- When the overlay is closed, Show next/previous Putboard opens the overlay already showing that Putboard.
- The last viewed Putboard is remembered device-locally for the next Activate Put; first launch/manual launch defaults to Clipboard History.
- Switching Putboards clears search, scrolls to the start, and selects the first card.
