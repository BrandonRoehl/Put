import Foundation

/// JSON encoding for the device-local locked Putboard UUID list.
nonisolated enum PutboardLockStateCoding {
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
    func lastViewedPutboardID() throws -> UUID? {
        guard let raw = try setting(forKey: PutboardSettingKeys.lastViewedPutboardID) else {
            return nil
        }
        return UUID(uuidString: raw)
    }

    func setLastViewedPutboardID(_ id: UUID?) throws {
        try setSetting(id?.uuidString ?? "", forKey: PutboardSettingKeys.lastViewedPutboardID)
    }

    /// Device-local locked Putboard UUIDs; never part of canonical Putboard snapshots
    /// or the CloudKit projection. Unknown/malformed entries are ignored.
    func lockedPutboardIDs() throws -> Set<UUID> {
        PutboardLockStateCoding.decode(try setting(forKey: PutboardSettingKeys.lockedPutboardIDs))
    }

    func setLockedPutboardIDs(_ ids: Set<UUID>) throws {
        try setSetting(
            PutboardLockStateCoding.encode(ids),
            forKey: PutboardSettingKeys.lockedPutboardIDs
        )
    }

    func isPutboardLocked(_ id: UUID) throws -> Bool {
        try lockedPutboardIDs().contains(id)
    }

    func addLockedPutboardID(_ id: UUID) throws {
        var locked = try lockedPutboardIDs()
        locked.insert(id)
        try setLockedPutboardIDs(locked)
    }

    func removeLockedPutboardID(_ id: UUID) throws {
        var locked = try lockedPutboardIDs()
        guard locked.remove(id) != nil else { return }
        try setLockedPutboardIDs(locked)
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
