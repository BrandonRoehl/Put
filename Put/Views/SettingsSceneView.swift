import SwiftUI

/// Content of the native SwiftUI Settings scene with the four settings tabs.
struct SettingsSceneView: View {
    let model: SettingsSceneModel

    var body: some View {
        if let generalModel = model.generalModel,
            let shortcutsModel = model.shortcutsModel,
            let rulesModel = model.rulesModel,
            let syncModel = model.syncModel
        {
            TabView {
                SettingsGeneralView(model: generalModel)
                    .tabItem {
                        Label(
                            SettingsTab.general.title,
                            systemImage: SettingsTab.general.symbolName
                        )
                    }
                SettingsShortcutsView(model: shortcutsModel)
                    .tabItem {
                        Label(
                            SettingsTab.shortcuts.title,
                            systemImage: SettingsTab.shortcuts.symbolName
                        )
                    }
                SettingsRulesView(model: rulesModel)
                    .tabItem {
                        Label(
                            SettingsTab.rules.title,
                            systemImage: SettingsTab.rules.symbolName
                        )
                    }
                SettingsSyncView(model: syncModel)
                    .tabItem {
                        Label(
                            SettingsTab.sync.title,
                            systemImage: SettingsTab.sync.symbolName
                        )
                    }
            }
            .frame(minWidth: 560, idealWidth: 660, minHeight: 420, idealHeight: 500)
        } else {
            ProgressView()
                .frame(width: 480, height: 320)
        }
    }
}
