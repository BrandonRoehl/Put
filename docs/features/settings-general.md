# Settings — General

Shared Settings chrome: a fixed 660×500 pt window whose centered title mirrors the active tab ("General" / "Shortcuts" / "Rules" / "Sync"), a centered icon tab bar below the title (selected tab in a white rounded tile with accent label), content below a divider, and a circular `?` help button at bottom right. Each tab's `?` opens a small inline popover explaining the tab.

## General tab rows

- **Startup**: "Launch Put on system startup" checkbox, default ON (screenshot default). Uses `SMAppService.mainApp` registration; reflects actual system status.
- **Integration**:
  - "Enable Direct Paste" checkbox, default ON, subtitle "Automatically insert Registers into the active application". In builds without Direct Paste support, row and subtitle are visible but greyed out, disabled, and unwired.
  - Accessibility status line under Enable Direct Paste when supported and enabled but not granted: "Accessibility permission needed" + "Open System Settings…".
  - "Always paste as Plain Text" checkbox, default OFF.
- **Files & Images**:
  - "File and image storage" picker with two options: "Reference files on disk" (default) and "Store copies in Put". Applies to future captures only (details in `content-types-and-files.md`).
- **Other**:
  - "Enable sound effects" checkbox, default OFF. When on, one subtle system sound plays on a successful commit only (no sound on capture or overlay open).
  - "Show Put icon in the menu bar" checkbox, default ON (details in `menu-bar-and-menus.md`).
- **History capacity**: slider with four snap stops labelled 100 / 1,000 / 10,000 / 100,000, default 1,000; impacts Clipboard History only. While iCloud Sync is enabled, this is the one synchronized app setting and changes apply on every device (see `clipboard-history.md`).
- **Clear Clipboard History** button: confirmation before deleting every Register in the current device's Clipboard History; custom Putboards untouched. Sync-eligible deletions propagate; Local-only Registers on other devices remain.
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
| Enable sound effects | OFF |
| Show Put icon in the menu bar | ON |
| History capacity | 1,000 (synchronized while iCloud Sync is enabled) |

Every setting except History capacity remains device-local when sync is enabled.
