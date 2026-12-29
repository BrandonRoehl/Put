import Foundation

enum PutboardSettingKeys {
    static let lastViewedPutboardID = "lastViewedPutboardID"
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
}
