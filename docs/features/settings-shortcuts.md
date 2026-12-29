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
- Duplicate in-app bindings and unavailable/system-rejected combos are rejected inline with a short message; the previous binding and displayed value are restored.
- Recording only captures keys while the field is active in the Settings window.

## Modifier pickers

- Quick Paste and Plain Text Mode both offer ⌘ Command, ⇧ Shift, ⌥ Option, ⌃ Control.
- Choosing the same modifier for both is rejected inline (the previous selection is kept) so modifier+digit cannot be ambiguous.
- Quick Paste helper badges (⌘1…⌘9) and the footer Plain Text Mode glyph reflect the currently configured modifiers and appear only while their modifier is held.

## Registration and storage

- Activate Put and Show next/previous Putboard use Carbon `RegisterEventHotKey`/`UnregisterEventHotKey` through a small wrapper and re-register at launch; no Accessibility or Input Monitoring permissions are needed and the mechanism is App Sandbox–safe.
- Quick Paste digit bindings use the same wrapper but register only while the Putboard overlay is open and unregister on close. They do not intercept number shortcuts in other apps while closed.
- Plain Text Mode is a held commit modifier, not an independently registered hotkey.
- Bindings are persisted in device-local settings (not synced). If registration fails, the previous working binding and displayed value remain active and an inline unavailable message explains the rejection.
- Missing/unbound hotkey does not block the app; only the affected shortcut does nothing.
