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

    func registers(onPutboard boardID: UUID) throws -> [RegisterSnapshot] {
        try registers().filter { $0.putboardID == boardID }
    }
}
