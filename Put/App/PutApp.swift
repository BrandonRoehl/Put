import SwiftUI

@main
struct PutApp: App {
	@NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

	var body: some Scene {
		Settings {
			SettingsSceneView(
				model: appDelegate.settingsSceneModel,
				settingsOpener: appDelegate.settingsSceneOpener
			)
			.onAppear { appDelegate.dismissOverlayForSettings() }
		}
		.defaultSize(
			width: SettingsWindowMetrics.initialWidth,
			height: SettingsWindowMetrics.initialHeight
		)
		.windowResizability(.contentMinSize)
	}
}
