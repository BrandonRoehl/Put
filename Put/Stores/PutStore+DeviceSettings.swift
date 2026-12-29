import Foundation

enum PutboardSettingKeys {
    static let lastViewedPutboardID = "lastViewedPutboardID"
}

enum GeneralSettingKeys {
    static let launchAtLogin = "launchAtLogin"
    static let alwaysPastePlainText = "alwaysPastePlainText"
    static let soundEffectsEnabled = "soundEffectsEnabled"
    static let showMenuBarIcon = "showMenuBarIcon"
}

enum GeneralSettingDefaults {
    static let launchAtLogin = true
    static let alwaysPastePlainText = false
    static let soundEffectsEnabled = false
    static let showMenuBarIcon = true
}

extension PutStore {
    /// Device-local only; never part of the CloudKit projection.
    func lastViewedPutboardID() throws -> UUID? {
        guard let raw = try setting(forKey: PutboardSettingKeys.lastViewedPutboardID) else {
            return nil
        }
        return UUID(uuidString: raw)
    }

    func setLastViewedPutboardID(_ id: UUID?) throws {
        try setSetting(id?.uuidString ?? "", forKey: PutboardSettingKeys.lastViewedPutboardID)
    }

    /// Device-local Direct Paste toggle; defaults ON in supported builds.
    func directPasteEnabled() throws -> Bool {
        guard let raw = try setting(forKey: DirectPasteSettings.settingKey) else {
            return DirectPasteSettings.defaultEnabled
        }
        switch raw.lowercased() {
        case "true", "1", "yes":
            return true
        case "false", "0", "no":
            return false
        default:
            return DirectPasteSettings.defaultEnabled
        }
    }

    func setDirectPasteEnabled(_ enabled: Bool) throws {
        try setSetting(enabled ? "true" : "false", forKey: DirectPasteSettings.settingKey)
    }

    func registers(onPutboard boardID: UUID) throws -> [RegisterSnapshot] {
        try registers().filter { $0.putboardID == boardID }
    }

    /// Device-local launch-at-login preference. The live status comes from the service.
    func launchAtLogin() throws -> Bool {
        try boolSetting(
            forKey: GeneralSettingKeys.launchAtLogin,
            default: GeneralSettingDefaults.launchAtLogin
        )
    }

    func setLaunchAtLogin(_ enabled: Bool) throws {
        try setBoolSetting(enabled, forKey: GeneralSettingKeys.launchAtLogin)
    }

    /// Device-local Always paste as Plain Text preference; defaults OFF.
    func alwaysPastePlainText() throws -> Bool {
        try boolSetting(
            forKey: GeneralSettingKeys.alwaysPastePlainText,
            default: GeneralSettingDefaults.alwaysPastePlainText
        )
    }

    func setAlwaysPastePlainText(_ enabled: Bool) throws {
        try setBoolSetting(enabled, forKey: GeneralSettingKeys.alwaysPastePlainText)
    }

    /// Device-local commit sound preference; defaults OFF.
    func soundEffectsEnabled() throws -> Bool {
        try boolSetting(
            forKey: GeneralSettingKeys.soundEffectsEnabled,
            default: GeneralSettingDefaults.soundEffectsEnabled
        )
    }

    func setSoundEffectsEnabled(_ enabled: Bool) throws {
        try setBoolSetting(enabled, forKey: GeneralSettingKeys.soundEffectsEnabled)
    }

    /// Device-local menu bar icon preference; defaults ON.
    func showMenuBarIcon() throws -> Bool {
        try boolSetting(
            forKey: GeneralSettingKeys.showMenuBarIcon,
            default: GeneralSettingDefaults.showMenuBarIcon
        )
    }

    func setShowMenuBarIcon(_ visible: Bool) throws {
        try setBoolSetting(visible, forKey: GeneralSettingKeys.showMenuBarIcon)
    }

    private func boolSetting(forKey key: String, default defaultValue: Bool) throws -> Bool {
        guard let raw = try setting(forKey: key) else { return defaultValue }
        switch raw.lowercased() {
        case "true", "1", "yes":
            return true
        case "false", "0", "no":
            return false
        default:
            return defaultValue
        }
    }

    private func setBoolSetting(_ value: Bool, forKey key: String) throws {
        try setSetting(value ? "true" : "false", forKey: key)
    }
}
