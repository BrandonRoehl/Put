import SwiftUI

@main
struct PutApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsSceneView(model: appDelegate.settingsSceneModel)
                .onAppear { appDelegate.dismissOverlayForSettings() }
        }
    }
}
