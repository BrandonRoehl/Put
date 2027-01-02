# Settings — General

Shared Settings uses the native SwiftUI `Settings` scene with standard macOS Settings tabs ("General" / "Shortcuts" / "Rules" / "Sync" / "MCP"; Direct builds append "Updates"), a resizable native window with a 520 × 420 pt minimum and a 600 × 600 pt initial size, and grouped `Form` sections with section footer captions. Selected tab raw identifiers stay stable; an unknown or unavailable selection (such as `updates` in Put MAS) falls back to General.

## Opening Settings

- Preferences… from any app menu entry activates Put and brings Settings to the front on the current Space as the key window.
- If Settings is already open behind another app, hidden, or minimized, the same window is restored and focused; no second Settings window is created.
- Settings behaves as a normal window after it opens. Closing it follows normal macOS focus behavior and does not reactivate the previously frontmost app.

## General tab rows

- **Startup**: "Launch Put on system startup" checkbox, default ON (screenshot default). Uses `SMAppService.mainApp` registration; reflects actual system status.
- **Integration**:
  - "Enable Direct Paste" checkbox, default ON, subtitle "Automatically insert Registers into the active application". In builds without Direct Paste support, row and subtitle are visible but greyed out, disabled, and unwired.
  - Accessibility status line under Enable Direct Paste when supported and enabled but not granted: "Accessibility permission needed" + "Open System Settings…".
  - "Always paste as Plain Text" checkbox, default OFF.
- **Files & Images**:
  - "File and image storage" picker with two options: "Reference files on disk" (default) and "Store copies in Put". Applies to future captures only (details in `content-types-and-files.md`).
  - "Paste images as files" checkbox, default OFF. Device-local, read at commit time so changes apply immediately, and never synced. When on, image Register commits also append an exported `public.file-url` representation per image item (details in `content-types-and-files.md`).
- **Other**:
  - "Enable sound effects" checkbox, default OFF. When on, one subtle system sound plays on a successful commit only (no sound on capture or overlay open).
  - "Show Put icon in the menu bar" checkbox, default ON (details in `menu-bar-and-menus.md`).
- **History capacity**: slider with four snap stops labelled 100 / 1,000 / 10,000 / 100,000, default 1,000; impacts Clipboard History only. While iCloud Sync is enabled, this is the one synchronized app setting and changes apply on every device (see `clipboard-history.md`).
- **Clear Clipboard History** button: confirmation before deleting every Register in the current device's Clipboard History; custom Register Bins untouched. Sync-eligible deletions propagate; Local-only Registers on other devices remain.
- **Privacy**:
  - "Pasteboard access" status row: Allowed / Not requested yet / Asks each time / Denied; "Open System Settings…" button when system settings list Put.
  - Status updates automatically with `accessBehavior`; background capture pauses and the banner appears under `.ask` or `.alwaysDeny` (see `permissions-and-status.md`). Explicit commits remain available.

## Defaults summary

| Setting | Default |
| --- | --- |
| Launch Put on system startup | ON |
| Enable Direct Paste | ON (supported builds only; greyed otherwise) |
| Always paste as Plain Text | OFF |
| File and image storage | Reference files on disk |
| Paste images as files | OFF |
| Enable sound effects | OFF |
| Show Put icon in the menu bar | ON |
| History capacity | 1,000 (synchronized while iCloud Sync is enabled) |

Every setting except History capacity remains device-local when sync is enabled.
