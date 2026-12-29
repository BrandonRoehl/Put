# Settings — Shortcuts

## Rows and defaults

- **Activate Put**: default ⇧⌘V. Opens/toggles the Putboard overlay.
- **Show next Putboard**: default ⌘].
- **Show previous Putboard**: default ⌘[.
- **Quick Paste**: modifier picker (default ⌘ Command) + literal `1…9`.
- **Plain Text Mode**: modifier picker (default ⇧ Shift).
- Hotkey rows have a clear `×` button to unbind the shortcut; unbinding is allowed (menu bar icon still opens the overlay; Quick Paste/Plain Text modifier pickers remain set to a modifier).
- Help `?` button bottom-right opens an inline explanation popover.

## Shortcut recorder

- Clicking a hotkey field enters recording state showing "Press shortcut…".
- Pressing a modifier + key combo records it; Esc cancels and restores the previous binding.
- Duplicate in-app bindings and unavailable/system-rejected combos are rejected inline with a short message; the previous binding is restored.
- Recording only captures keys while the field is active in the Settings window.

## Modifier pickers

- Quick Paste and Plain Text Mode both offer ⌘ Command, ⇧ Shift, ⌥ Option, ⌃ Control.
- Choosing the same modifier for both is rejected inline (the previous selection is kept) so modifier+digit cannot be ambiguous.
- Quick Paste helper badges (⌘1…⌘9) and the footer Plain Text Mode glyph reflect the currently configured modifiers and appear only while their modifier is held.

## Registration and storage

- Global hotkeys use Carbon `RegisterEventHotKey`/`UnregisterEventHotKey` through a small wrapper; no Accessibility or Input Monitoring permissions are needed and the mechanism is App Sandbox–safe.
- Bindings are persisted in device-local settings (not synced) and restored at launch. If registration fails, the field shows an unavailable state and the previous working binding is kept.
- Missing/unbound hotkey does not block the app; only the affected shortcut does nothing.
