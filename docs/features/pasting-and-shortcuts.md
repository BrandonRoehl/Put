# Pasting and shortcuts

Shortcuts.app and Siri actions live in [app-intents.md](app-intents.md). The
shortcuts below are Put’s global keyboard shortcuts.

## Commit matrix

- Default commit is rich/full snapshot: all stored representations, preserving clipboard formatting and multi-item state. When **Paste images as files** is on, image commits also append one exported `public.file-url` representation per image item (see `content-types-and-files.md`); export failure falls back to the normal snapshot.
- Double click, Enter, Quick Paste, context-menu Copy, and a scoped Command-C commit only their single intended/focused Register even when several cards are selected; multi-selection never turns a commit into a bulk commit. Command-C commits only while the Register preview is closed, the search field is not focused, and Register Bin rename is not active.
- Holding the Plain Text Mode modifier (default ⇧, configurable in Shortcuts) while pressing Enter or quick-pasting commits the plain-text projection only (see `content-types-and-files.md`).
- "Always paste as Plain Text" in General makes every commit plain regardless of modifier.
- Plain-text commit shows no extra badge; behavior is otherwise identical.
- Esc and click-outside dismiss without committing.
- An explicit commit may write its payload while background pasteboard capture is paused by privacy settings (see `permissions-and-status.md`).
- After a commit write succeeds, the committed Register moves to the front of its current Register Bin by refreshing its entry time; capture time is unchanged. This applies to every commit path and every Register Bin, and the refreshed entry time syncs like a move.

## Direct Paste (supported builds, permission granted)

- Hide the overlay, reactivate the previous app, and write the chosen payload to the general pasteboard.
- Wait up to 2 seconds for the previous app to become frontmost before synthesizing ⌘V. If activation fails or times out, do not post the keystroke; leave the payload on the pasteboard and show the copy-only toast.
- After a successful synthesized paste, show a transient Liquid Glass toast naming the Register kind label in sentence case plus "put directly" (for example "Text put directly" or "3 files put directly") without a ⌘V keycap.
- After a successful synthesized paste, Put leaves the chosen payload on the system pasteboard so a subsequent ⌘V repeats it and ignores its own pasteboard write by exact change count so no new Register is created.
- Empty/supported-only rules apply as in capture.

## Copy-only path (Direct Paste unavailable, disabled, denied, or activation failed)

- Write the chosen payload to the general pasteboard, close the overlay, reactivate the previous app; the user presses ⌘V.
- Show a transient Liquid Glass toast on the active screen: top-center just below the menu bar, hugging its content up to a max width that wraps long messages. The message uses the Register kind label in sentence case plus footer counts and "put on system clipboard" (for example "Text put on system clipboard", "3 files put on system clipboard", "5 items put on system clipboard"), with a `⌘V` keycap hint beneath it.
- Toast timing: fade in 0.15 s, hold 2.0 s, fade out 0.3 s. Click-through, never takes focus; a new commit replaces/restarts the same toast; VoiceOver announces it (with "Press Command V to paste." only when the keycap is shown).
- This path never requires Accessibility in unsupported builds.

## Accessibility flow for Direct Paste

- Direct Paste is on by default in supported builds; Put requests Accessibility the first time a Direct Paste commit is attempted.
- If not granted, the commit falls back to the copy-only path (toast shown), and General shows an "Accessibility permission needed — Open System Settings…" status line under Enable Direct Paste.
- Toggling Enable Direct Paste on in Settings requests Accessibility immediately; toggling it off stops all checks and always uses copy-only.
- Unsupported builds grey out the row and subtitle and never call Accessibility APIs.

## Global shortcuts

Activate Put and Show next/previous Register Bin are registered with Carbon `RegisterEventHotKey` at launch, so no Input Monitoring or Accessibility permission is needed and they work sandboxed in the Mac App Store build. Defaults:

| Action | Default |
| --- | --- |
| Activate Put | ⇧⌘V |
| Show next Register Bin | ⌘] |
| Show previous Register Bin | ⌘[ |
| Quick Paste | ⌘ + 1…9 |
| Plain Text Mode | ⇧ (held while committing) |

- Activate Put toggles the Register Bin overlay from any app.
- Quick Paste digit hotkeys register only while the Register Bin overlay is open and unregister when it closes. They never consume ⌘1…⌘9 (or configured equivalents) in another app while the overlay is closed.
- Plain Text Mode is read from the held modifier during a commit; it is not a standalone global hotkey.
- All bindings live in Settings → Shortcuts and are rebindable; clearing hotkeys removes the global binding (menu bar icon still opens the overlay).
