import Foundation
import SwiftData

extension SwiftDataPutStore {
    func fetchPutboard(id: UUID) throws -> Putboard? {
        let descriptor = FetchDescriptor<Putboard>(predicate: #Predicate { $0.id == id })
        return try context.fetch(descriptor).first
    }

    func fetchRegister(id: UUID) throws -> Register? {
        let descriptor = FetchDescriptor<Register>(predicate: #Predicate { $0.id == id })
        return try context.fetch(descriptor).first
    }

    func fetchSetting(key: String) throws -> AppSetting? {
        let descriptor = FetchDescriptor<AppSetting>(predicate: #Predicate { $0.key == key })
        return try context.fetch(descriptor).first
    }

    /// Stages the canonical history-capacity setting without saving.
    func stageHistoryCapacity(_ count: Int, updatedAt: Date?) throws {
        if let model = try fetchSetting(key: HistoryCapacity.settingKey) {
            model.value = String(count)
            model.updatedAt = updatedAt
        } else {
            context.insert(
                AppSetting(
                    key: HistoryCapacity.settingKey,
                    value: String(count),
                    updatedAt: updatedAt
                )
            )
        }
    }

    func apply(_ board: PutboardSnapshot, to model: Putboard) {
        model.isClipboardHistory = board.isClipboardHistory
        model.name = board.name
        model.colorName = board.colorName
        model.orderIndex = board.orderIndex
        model.updatedAt = board.updatedAt
    }

    func apply(_ register: RegisterSnapshot, to model: Register) {
        model.putboardID = register.putboardID
        model.kindRawValue = register.kind.rawValue
        model.text = register.text
        model.sourceAppBundleID = register.sourceAppBundleID
        model.sourceAppName = register.sourceAppName
        model.snapshotPayload = register.snapshotPayload
        model.localPayload = register.localPayload
        model.localMetadataPayload = register.localMetadataPayload
        model.isSyncEligible = register.isSyncEligible
        model.captureTime = register.captureTime
        model.entryTime = register.entryTime
        model.updatedAt = register.updatedAt
    }
}
