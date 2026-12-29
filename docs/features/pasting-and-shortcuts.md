# Pasting and shortcuts

## Commit matrix

- Default commit is rich/full snapshot: all stored representations, preserving clipboard formatting and multi-item state.
- Holding the Plain Text Mode modifier (default ⇧, configurable in Shortcuts) while clicking, pressing Enter, or quick-pasting commits the plain-text projection only (see `content-types-and-files.md`).
- "Always paste as Plain Text" in General makes every commit plain regardless of modifier.
- Plain-text commit shows no extra badge; behavior is otherwise identical.
- Esc and click-outside dismiss without committing.

## Direct Paste (supported builds, permission granted)

- Hide the overlay, reactivate the previous app, write the chosen payload to the general pasteboard, and synthesize ⌘V.
- Put leaves the chosen payload on the system pasteboard afterward (subsequent ⌘V repeats it) and ignores its own pasteboard writes so no new Register is created.
- Empty/supported-only rules apply as in capture.

## Copy-only path (Direct Paste unavailable, disabled, or Accessibility denied)

- Write the chosen payload to the general pasteboard, close the overlay, reactivate the previous app; the user presses ⌘V.
- Show a transient Liquid Glass toast on the active screen: top-center just below the menu bar, sentence-case "Snippet put on system clipboard" with a `⌘V` keycap hint beneath it.
- Toast timing: fade in 0.15 s, hold 2.0 s, fade out 0.3 s. Click-through, never takes focus; a new commit replaces/restarts the same toast; VoiceOver announces it.
- This path never requires Accessibility in unsupported builds.

## Accessibility flow for Direct Paste

- Direct Paste is on by default in supported builds; Put requests Accessibility the first time a Direct Paste commit is attempted.
- If not granted, the commit falls back to the copy-only path (toast shown), and General shows an "Accessibility permission needed — Open System Settings…" status line under Enable Direct Paste.
- Toggling Enable Direct Paste on in Settings requests Accessibility immediately; toggling it off stops all checks and always uses copy-only.
- Unsupported builds grey out the row and subtitle and never call Accessibility APIs.

## Global shortcuts

Registered with Carbon `RegisterEventHotKey` so no Input Monitoring or Accessibility permission is needed and the app works sandboxed in the Mac App Store build. Defaults:

| Action | Default |
| --- | --- |
| Activate Put | ⇧⌘V |
| Show next Putboard | ⌘] |
| Show previous Putboard | ⌘[ |
| Quick Paste | ⌘ + 1…9 |
| Plain Text Mode | ⇧ (held while committing) |

- Activate Put toggles the Putboard overlay from any app.
- All bindings live in Settings → Shortcuts and are rebindable; clearing hotkeys removes the global binding (menu bar icon still opens the overlay).
