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
| Local MCP server (opt-in, off by default) | Loopback listener; `com.apple.security.network.server` in the sandboxed build; no TCC prompt |
| Input Monitoring, Screen Recording, Full Disk Access, Automation | Never requested/needed |

## Pasteboard access (privacy) flow

- Put does not force a clipboard read at launch and shows no onboarding.
- `.default` (never prompted): no warning UI and General shows "Not requested yet". The first background snapshot read may naturally trigger the system prompt; the state then normally becomes `.ask`.
- `.alwaysAllow`: background capture runs normally and General shows "Allowed".
- `.ask`: General shows "Asks each time". Put pauses background capture instead of prompting on every poll; the user must choose Always Allow in System Settings for automatic history capture.
- `.alwaysDeny`: General shows "Denied" and background capture remains paused.
- While `.ask` or `.alwaysDeny` applies:
  - Existing Registers remain browsable.
  - General → Privacy shows "Open System Settings…" when Put is listed there.
  - The Register Bin overlay shows a slim Liquid Glass banner between the top bar and cards: "Put can't read the clipboard. Allow Pasteboard access in System Settings." with an Open System Settings button.
  - Put never reads or modifies the pasteboard for background monitoring. An explicit user commit may still write its chosen payload and show the normal copy-only toast or perform Direct Paste; this user-originated action is not background capture.
- When access returns to `.alwaysAllow`, capture resumes automatically and the banner disappears. Put does not clear or alter the pasteboard as part of denial handling or permission recovery.

## Direct Paste Accessibility flow

- Supported builds only. Unsupported builds keep the Enable Direct Paste row and subtitle visible but greyed out, disabled, and never call Accessibility APIs.
- Accessibility is requested the first time a Direct Paste commit is attempted (not at launch, not when the overlay opens).
- If not granted: the commit falls back to copy-only + the kind-based "put on system clipboard" toast (for example "Text put on system clipboard"), and General shows "Accessibility permission needed — Open System Settings…" under Enable Direct Paste.
- Toggling Enable Direct Paste ON in Settings immediately requests Accessibility; toggling it OFF stops all accessibility checks and commits always use copy-only.
- No other TCC permission is requested by this flow.

## General Privacy section

- "Pasteboard access" status row (Allowed / Not requested yet / Asks each time / Denied) and Open System Settings button when applicable.
- Accessibility status line under Enable Direct Paste only when supported and enabled but not granted.
- Status updates reactively from system state without requiring a restart.
