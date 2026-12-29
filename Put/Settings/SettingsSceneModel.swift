import Observation

/// Holds the Settings tab models once the app delegate has wired them.
@Observable
final class SettingsSceneModel {
    var generalModel: GeneralSettingsModel?
    var shortcutsModel: ShortcutsSettingsModel?
    var rulesModel: CaptureRulesModel?
    var syncModel: SyncSettingsModel?
}
