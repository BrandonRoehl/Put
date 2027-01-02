import AppKit

/// Tracks a temporary Space move so the Settings window's original behavior returns.
final class SettingsWindowSpaceRestoration {
	weak var window: NSWindow?
	let behavior: NSWindow.CollectionBehavior
	let token: Int

	init(
		window: NSWindow,
		behavior: NSWindow.CollectionBehavior,
		token: Int
	) {
		self.window = window
		self.behavior = behavior
		self.token = token
	}
}
