# Let Sparkle manage updates and Put present quiet reminders

Put runs without a Dock icon and often starts at login, so an unsolicited update window can interrupt work in another app. The Direct build uses Sparkle's standard updater and gentle scheduled reminders, with one application-lifetime MainActor controller driving both app menu entry points, the Updates tab and local notifications. Sparkle owns scheduling, eligibility, skipped versions, download, validation, installation and relaunch.

## Consequences

- Start once from normal app composition, independent of status item visibility and Settings lifetime. Inject a Sparkle adapter and notification service. Expose one observable state with display version, build identity, readiness and permitted actions. Revalidate at invocation because AppKit builds menus on demand and leaves automatic enabling off.
- Scheduled discovery stays quiet even near launch. Keep the pending Sparkle session reachable via the menu and Settings when alerts are denied. User actions bring forward Sparkle's standard UI. Allow required authorization and installation interactions. A downloaded archive alone does not establish readiness to restart.
- Use Sparkle's own observable preferences for scheduling and installation. Default to daily checks and manual installation. Automatic installation is opt-in and may finish at normal quit. Never force a quit. All update preferences and reminder history stay on this Mac under ADR-0005.
- Ask for local alert permission on the first interactive launch, never during login startup. Keep CloudKit push capabilities on both builds. Deduplicate scheduled reminders by build across launches and retire stale alerts. A notification click must resolve the current action, never install an arbitrary version from its payload.
- Apply ADR-0006 to asynchronous notification work. Reject stale completions after replacement, preference changes and teardown. Exercise these races through fakes and test the signed Sparkle integration separately.

## Considered options

- Default scheduled alerts can leave a background agent's update window behind other apps.
- A separate polling loop or custom installer would duplicate Sparkle's scheduling and validation and could disagree with its active session.

See [Sparkle gentle reminders](https://sparkle-project.org/documentation/gentle-reminders/) and [updater API](https://sparkle-project.org/documentation/api-reference/Classes/SPUUpdater.html).
