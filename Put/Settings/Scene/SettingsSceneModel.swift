import Observation

/// The five tab models needed by the Settings scene.
struct SettingsSceneContent {
    let generalModel: GeneralSettingsModel
    let shortcutsModel: ShortcutsSettingsModel
    let rulesModel: CaptureRulesModel
    let syncModel: SyncSettingsModel
    let mcpModel: MCPSettingsModel
}

/// Holds the Settings scene content once the app delegate has wired it.
@Observable
final class SettingsSceneModel {
    var content: SettingsSceneContent?
}
