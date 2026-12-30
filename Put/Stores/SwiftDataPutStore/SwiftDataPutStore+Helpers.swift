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
        model.searchableText = register.searchableText
        model.isSyncEligible = register.isSyncEligible
        model.captureTime = register.captureTime
        model.entryTime = register.entryTime
        model.updatedAt = register.updatedAt
    }
}

extension SwiftDataPutStore {
    var entryStep: TimeInterval { 0.001 }

    func saveOrRollback() throws {
        do {
            if let injectedSaveFailure {
                self.injectedSaveFailure = nil
                throw injectedSaveFailure
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    func isHistoryBoard(_ model: Putboard) -> Bool {
        model.isClipboardHistory || model.id == PutboardIdentifiers.clipboardHistory
    }

    func freshEntryBase(after latest: Date?, now: Date) -> Date {
        guard let latest, latest >= now else { return now }
        return latest.addingTimeInterval(entryStep)
    }

    func boardModelOrder(_ lhs: Putboard, _ rhs: Putboard) -> Bool {
        if lhs.orderIndex != rhs.orderIndex { return lhs.orderIndex < rhs.orderIndex }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    func evictOverflowingHistory(at date: Date, capacity: Int? = nil) throws -> [UUID] {
        let limit: Int
        if let capacity {
            limit = max(0, capacity)
        } else {
            limit = max(0, try historyCapacity())
        }
        let all = try context.fetch(FetchDescriptor<Register>())
        let history =
            all
            .filter { $0.putboardID == PutboardIdentifiers.clipboardHistory }
            .map { RegisterSnapshot(model: $0) }
            .sorted { StorageSnapshotSorting.registers($0, $1) }
        guard history.count > limit else { return [] }
        let evicted = Array(history.dropFirst(limit))
        let modelsByID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        for snapshot in evicted {
            if let model = modelsByID[snapshot.id] {
                context.delete(model)
            }
        }
        return evicted.map(\.id)
    }
}
