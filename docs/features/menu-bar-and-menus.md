# Menu bar and menus

Put runs as a menu-bar agent (`LSUIElement`, no Dock icon).

## Status item

- Icon: `AppTitlebar`, the Register Stack vector template matched to the app icon.
- Left-click toggles the Register Bin overlay (same as Activate Put: ⇧⌘V).
- Right-click / control-click shows the app menu.
- Unchecking "Show Put icon in the menu bar" hides the status item; the global hotkeys keep working and no Dock icon appears.

## App menu

Presented from the status-item right-click and the overlay's ellipsis button:

- Preferences… (⌘,): activates Put and opens the Settings window in front (General by default), restoring an existing Settings window if needed. In the app-shell ticket (#2) this item is visible but disabled; the General settings ticket (#10) enables and wires it.
- About Put: standard About panel (app symbol, name Put, version/build, copyright).
- Check for Updates…: Direct builds only, directly below About Put. The title reflects the live Sparkle session: Check for Updates…, disabled Checking for Updates… while a check runs, Update to <display version>… for an eligible deferred offer, or Restart to Update to <display version>… only when Sparkle reports a staged install can resume. A pending offer remains actionable even while Sparkle reports a session in progress. Enabled state and action are set explicitly from the live update controller; menus are rebuilt on demand without starting a check. It dismisses the overlay with `onMenuAction` before presenting Sparkle's standard UI. Put MAS never includes the action.
- Direct Release enables daily scheduled checks by default through Sparkle's plist defaults with automatic installation off; stored Sparkle preferences remain authoritative. Ordinary scheduled offers are handled gently by Put even near launch so they do not steal focus.
- Help ▸: "Put Help" opens `https://github.com/BrandonRoehl/Put#readme` in the default browser.
- Quit Put (⌘Q).

The app-shell ticket wires About, Help, Quit, and ellipsis immediately and never exposes a clickable no-op Preferences action.

## Launch behavior

- Manual launch (Finder, Spotlight, Launchpad, Xcode run): Put starts, adds the menu bar item, and opens the Register Bin overlay once so the user sees it launch.
- Manual reopen of the running app (Finder `.app`, Spotlight, Launchpad, `open -a Put`, Xcode run) performs the overlay toggle: closed opens without taking focus; open at the triggering click dismisses and stays closed. The click that dismisses the overlay is an outside interaction, so a subsequent unrelated dismissal means the next reopen opens the overlay.
- Background/login launch (Launch Put on system startup via `SMAppService.mainApp`): Put only adds the menu bar item and does not open the Register Bin overlay.
- Launch reason is captured at `applicationDidFinishLaunching` from the Apple event (`kAEOpenApplication` with `keyAELaunchedAsLogInItem`).
- There is no first-launch onboarding screen and no automatic overlay on background launch.

## Status item visibility edge

If the menu bar icon is hidden and the user has no global shortcut bound, Put remains a background agent; Preferences remains reachable via the app menu while the overlay is open or by reopening the app manually.
