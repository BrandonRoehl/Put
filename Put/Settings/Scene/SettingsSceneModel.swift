import Observation

/// The tab models needed by the Settings scene.
struct SettingsSceneContent {
    let generalModel: GeneralSettingsModel
    let shortcutsModel: ShortcutsSettingsModel
    let rulesModel: CaptureRulesModel
    let syncModel: SyncSettingsModel
    let mcpModel: MCPSettingsModel
    #if PUT_SPARKLE_SUPPORTED
        let updateController: UpdateController
    #endif
}

/// Holds the Settings scene content once the app delegate has wired it.
@Observable
final class SettingsSceneModel {
    var content: SettingsSceneContent?
}
