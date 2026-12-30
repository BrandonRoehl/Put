import Foundation
import SwiftData

extension SwiftDataPutStore {
    @discardableResult
    func createPutboard(
        name: String,
        color: PutboardPalette,
        at date: Date
    ) throws -> PutboardSnapshot {
        let existing = try context.fetch(FetchDescriptor<Putboard>())
        let nextOrder =
            (existing.filter { !isHistoryBoard($0) }.map(\.orderIndex).max() ?? 0) + 1
        let model = Putboard(
            id: UUID(),
            isClipboardHistory: false,
            name: PutboardRules.normalizedName(name) ?? PutboardRules.defaultName,
            colorName: color.rawValue,
            orderIndex: max(1, nextOrder),
            updatedAt: date
        )
        context.insert(model)
        try saveOrRollback()
        return PutboardSnapshot(model: model)
    }

    func renamePutboard(
        id: UUID,
        to name: String,
        at date: Date
    ) throws -> PutboardSnapshot? {
        guard let model = try fetchPutboard(id: id) else { return nil }
        guard !isHistoryBoard(model),
            let normalized = PutboardRules.normalizedName(name)
        else {
            return PutboardSnapshot(model: model)
        }
        model.name = normalized
        model.updatedAt = date
        try saveOrRollback()
        return PutboardSnapshot(model: model)
    }

    func recolorPutboard(
        id: UUID,
        color: PutboardPalette,
        at date: Date
    ) throws -> PutboardSnapshot? {
        guard let model = try fetchPutboard(id: id) else { return nil }
        guard !isHistoryBoard(model) else { return PutboardSnapshot(model: model) }
        model.colorName = color.rawValue
        model.updatedAt = date
        try saveOrRollback()
        return PutboardSnapshot(model: model)
    }

    func reorderPutboards(_ orderedCustomIDs: [UUID], at date: Date) throws {
        let all = try context.fetch(FetchDescriptor<Putboard>())
        let custom = all.filter { !isHistoryBoard($0) }.sorted(by: boardModelOrder)
        var ordered: [Putboard] = []
        var seen = Set<UUID>()
        for id in orderedCustomIDs {
            guard let model = custom.first(where: { $0.id == id }),
                seen.insert(id).inserted
            else {
                continue
            }
            ordered.append(model)
        }
        for model in custom where seen.insert(model.id).inserted {
            ordered.append(model)
        }
        for (index, model) in ordered.enumerated() where model.orderIndex != index + 1 {
            model.orderIndex = index + 1
            model.updatedAt = date
        }
        if let history = all.first(where: isHistoryBoard), history.orderIndex != 0 {
            history.orderIndex = 0
        }
        try saveOrRollback()
    }

    func deleteCustomPutboard(id: UUID, at date: Date) throws {
        guard let board = try fetchPutboard(id: id), !isHistoryBoard(board) else {
            return
        }
        let allRegisters = try context.fetch(FetchDescriptor<Register>())
        let modelsByID = Dictionary(uniqueKeysWithValues: allRegisters.map { ($0.id, $0) })
        let boardRegisters =
            allRegisters
            .filter { $0.putboardID == id }
            .map { RegisterSnapshot(model: $0) }
            .sorted { StorageSnapshotSorting.registers($0, $1) }
        let historyLatest =
            allRegisters
            .filter { $0.putboardID == PutboardIdentifiers.clipboardHistory }
            .compactMap(\.entryTime)
            .max()
        let base = freshEntryBase(after: historyLatest, now: date)
        for (index, snapshot) in boardRegisters.enumerated() {
            guard let model = modelsByID[snapshot.id] else { continue }
            model.putboardID = PutboardIdentifiers.clipboardHistory
            model.entryTime = base.addingTimeInterval(-Double(index) * entryStep)
            model.updatedAt = date
            model.searchableText = snapshot.searchableText
        }
        let evictedIDs = try evictOverflowingHistory(at: date)
        let remainingBoards = try context.fetch(FetchDescriptor<Putboard>())
            .filter { !isHistoryBoard($0) && $0.id != id }
            .sorted(by: boardModelOrder)
        for (index, model) in remainingBoards.enumerated() where model.orderIndex != index + 1 {
            model.orderIndex = index + 1
        }
        if let lockSetting = try fetchSetting(key: PutboardSettingKeys.lockedPutboardIDs) {
            var locked = PutboardLockStateCoding.decode(lockSetting.value)
            if locked.remove(id) != nil {
                lockSetting.value = PutboardLockStateCoding.encode(locked)
                lockSetting.updatedAt = date
            }
        }
        context.delete(board)
        try saveOrRollback()
        cleanupImageExports(for: evictedIDs)
    }
}
