# Permissions and status

## Minimum permissions

| Capability | Requirement |
| --- | --- |
| Pasteboard monitoring | None at TCC/entitlement level; subject to macOS pasteboard privacy (`NSPasteboard.accessBehavior`) |
| Global shortcuts | None (Carbon `RegisterEventHotKey`) |
| Direct Paste | Accessibility TCC permission; Direct (non-sandboxed) build only |
| Password/auto-generated/secure-input rules | None |
| Menu bar agent / launch at login | None (`LSUIElement`, `SMAppService.mainApp`) |
| iCloud sync (later ticket) | CloudKit entitlements + container |
| Input Monitoring, Screen Recording, Full Disk Access, Automation | Never requested/needed |

## Pasteboard access (privacy) flow

- Put does not force a clipboard read at launch and shows no onboarding.
- `accessBehavior == .default` (never prompted): no warning UI; macOS asks naturally on the first programmatic read (next copy). General shows "Not requested yet".
- When access is Allowed (`.alwaysAllow`): capture runs normally.
- When access is Ask each time (`.ask`) or Denied (`.alwaysDeny`):
  - Capture is paused; existing Registers remain browsable.
  - General → Privacy shows "Pasteboard access" status and "Open System Settings…" when Put is listed there.
  - The Putboard overlay shows a slim Liquid Glass banner between the top bar and cards: "Put can't read the clipboard. Allow Pasteboard access in System Settings." with an Open System Settings button.
  - Put never clears or alters the pasteboard when denied.
  - When access returns to Allowed, capture resumes automatically and the banner disappears.

## Direct Paste Accessibility flow

- Supported builds only. Unsupported builds keep the Enable Direct Paste row and subtitle visible but greyed out, disabled, and never call Accessibility APIs.
- Accessibility is requested the first time a Direct Paste commit is attempted (not at launch, not when the overlay opens).
- If not granted: the commit falls back to copy-only + "Snippet put on system clipboard" toast, and General shows "Accessibility permission needed — Open System Settings…" under Enable Direct Paste.
- Toggling Enable Direct Paste ON in Settings immediately requests Accessibility; toggling it OFF stops all accessibility checks and commits always use copy-only.
- No other TCC permission is requested by this flow.

## General Privacy section

- "Pasteboard access" status row (Allowed / Not requested yet / Asks each time / Denied) and Open System Settings button when applicable.
- Accessibility status line under Enable Direct Paste only when supported and enabled but not granted.
- Status updates reactively from system state without requiring a restart.
