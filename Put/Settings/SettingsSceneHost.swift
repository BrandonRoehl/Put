import AppKit
import Observation
import SwiftUI

/// Tracks which Settings tab is showing so each menu open starts on General.
@MainActor
@Observable
final class SettingsPresentationModel {
    var selectedTab: SettingsTab = SettingsChrome.defaultTab
}

/// Owns the SwiftUI Settings scene and presents it from the app menu.
@MainActor
final class SettingsSceneHost {
    private let presentation: SettingsPresentationModel
    private let openScene: @MainActor () -> Void

    init(
        generalModel: GeneralSettingsModel,
        shortcutsModel: ShortcutsSettingsModel,
        rulesModel: CaptureRulesModel,
        syncModel: SyncSettingsModel
    ) {
        let presentation = SettingsPresentationModel()
        self.presentation = presentation
        let settingsScene = NSHostingSceneRepresentation {
            Settings {
                SettingsRootView(
                    generalModel: generalModel,
                    shortcutsModel: shortcutsModel,
                    rulesModel: rulesModel,
                    syncModel: syncModel,
                    presentation: presentation
                )
            }
            .windowStyle(.hiddenTitleBar)
            .windowResizability(.contentSize)
        }
        NSApplication.shared.addSceneRepresentation(settingsScene)
        self.openScene = { settingsScene.environment.openSettings() }
    }

    func show() {
        presentation.selectedTab = SettingsChrome.defaultTab
        NSApp.activate(ignoringOtherApps: true)
        openScene()
    }
}
