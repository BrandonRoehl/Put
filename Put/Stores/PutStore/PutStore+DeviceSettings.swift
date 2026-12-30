import Foundation

/// JSON encoding for the device-local locked RegisterBin UUID list.
nonisolated enum RegisterBinLockStateCoding {
    static func decode(_ raw: String?) -> Set<UUID> {
        guard let raw, let data = raw.data(using: .utf8) else { return [] }
        guard let strings = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return Set(strings.compactMap { UUID(uuidString: $0) })
    }

    static func encode(_ ids: Set<UUID>) -> String {
        let strings = ids.map(\.uuidString).sorted()
        guard let data = try? JSONEncoder().encode(strings) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }
}

extension PutStore {
    /// Device-local only; never part of the CloudKit projection.
    func lastViewedRegisterBinID() throws -> UUID? {
        guard let raw = try setting(forKey: RegisterBinSettingKeys.lastViewedRegisterBinID) else {
            return nil
        }
        return UUID(uuidString: raw)
    }

    func setLastViewedRegisterBinID(_ id: UUID?) throws {
        try setSetting(id?.uuidString ?? "", forKey: RegisterBinSettingKeys.lastViewedRegisterBinID)
    }

    /// Device-local locked RegisterBin UUIDs; never part of canonical RegisterBin snapshots
    /// or the CloudKit projection. Unknown/malformed entries are ignored.
    func lockedRegisterBinIDs() throws -> Set<UUID> {
        RegisterBinLockStateCoding.decode(try setting(forKey: RegisterBinSettingKeys.lockedRegisterBinIDs))
    }

    func setLockedRegisterBinIDs(_ ids: Set<UUID>) throws {
        try setSetting(
            RegisterBinLockStateCoding.encode(ids),
            forKey: RegisterBinSettingKeys.lockedRegisterBinIDs
        )
    }

    func isRegisterBinLocked(_ id: UUID) throws -> Bool {
        try lockedRegisterBinIDs().contains(id)
    }

    func addLockedRegisterBinID(_ id: UUID) throws {
        var locked = try lockedRegisterBinIDs()
        locked.insert(id)
        try setLockedRegisterBinIDs(locked)
    }

    func removeLockedRegisterBinID(_ id: UUID) throws {
        var locked = try lockedRegisterBinIDs()
        guard locked.remove(id) != nil else { return }
        try setLockedRegisterBinIDs(locked)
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

    func registers(onRegisterBin boardID: UUID) throws -> [RegisterSnapshot] {
        try registers().filter { $0.registerBinID == boardID }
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

    /// Device-local screen-sharing visibility preference; defaults ON.
    func showPutDuringScreenSharing() throws -> Bool {
        try boolSetting(
            forKey: GeneralSettingKeys.showPutDuringScreenSharing,
            default: GeneralSettingDefaults.showPutDuringScreenSharing
        )
    }

    func setShowPutDuringScreenSharing(_ visible: Bool) throws {
        try setBoolSetting(visible, forKey: GeneralSettingKeys.showPutDuringScreenSharing)
    }

    /// Device-local paste-images-as-files preference; defaults OFF and is read at commit time.
    func pasteImagesAsFiles() throws -> Bool {
        try boolSetting(
            forKey: GeneralSettingKeys.pasteImagesAsFiles,
            default: GeneralSettingDefaults.pasteImagesAsFiles
        )
    }

    func setPasteImagesAsFiles(_ enabled: Bool) throws {
        try setBoolSetting(enabled, forKey: GeneralSettingKeys.pasteImagesAsFiles)
    }

    /// Device-local iCloud Sync toggle; defaults OFF.
    func iCloudSyncEnabled() throws -> Bool {
        try boolSetting(forKey: SyncSettingKeys.iCloudSyncEnabled, default: false)
    }

    func setICloudSyncEnabled(_ enabled: Bool) throws {
        try setBoolSetting(enabled, forKey: SyncSettingKeys.iCloudSyncEnabled)
    }

    /// Device-local Rules settings. Seeds the default excluded apps once on first load;
    /// an explicitly saved empty list remains empty across launches.
    func rulesSettings() throws -> RulesSettings {
        let confidential = try boolSetting(
            forKey: RulesSettingKeys.ignoreConfidentialData,
            default: RulesSettings.standard.ignoreConfidentialData
        )
        let autoGenerated = try boolSetting(
            forKey: RulesSettingKeys.ignoreAutoGeneratedContent,
            default: RulesSettings.standard.ignoreAutoGeneratedContent
        )
        let excluded: [ExcludedApp]
        if let raw = try setting(forKey: RulesSettingKeys.excludedApps) {
            excluded = Self.decodeExcludedApps(raw)
        } else {
            excluded = ExcludedApp.seeded
            try setExcludedApps(excluded)
        }
        return RulesSettings(
            ignoreConfidentialData: confidential,
            ignoreAutoGeneratedContent: autoGenerated,
            excludedApps: excluded
        )
    }

    func setRulesSettings(_ settings: RulesSettings) throws {
        try setBoolSetting(
            settings.ignoreConfidentialData,
            forKey: RulesSettingKeys.ignoreConfidentialData
        )
        try setBoolSetting(
            settings.ignoreAutoGeneratedContent,
            forKey: RulesSettingKeys.ignoreAutoGeneratedContent
        )
        try setExcludedApps(settings.excludedApps)
    }

    func setExcludedApps(_ apps: [ExcludedApp]) throws {
        let data = try JSONEncoder().encode(apps)
        try setSetting(
            String(decoding: data, as: UTF8.self),
            forKey: RulesSettingKeys.excludedApps
        )
    }

    private static func decodeExcludedApps(_ raw: String) -> [ExcludedApp] {
        guard let data = raw.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([ExcludedApp].self, from: data)) ?? []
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
