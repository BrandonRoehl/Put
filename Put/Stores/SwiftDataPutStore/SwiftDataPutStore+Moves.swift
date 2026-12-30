import Foundation
import SwiftData

extension SwiftDataPutStore {
    @discardableResult
    func moveRegisters(
        ids: [UUID],
        toPutboard destinationID: UUID,
        at date: Date
    ) throws -> [RegisterSnapshot] {
        try requirePutboardExists(destinationID)
        var seen = Set<UUID>()
        var models: [Register] = []
        for id in ids where seen.insert(id).inserted {
            guard let model = try fetchRegister(id: id) else {
                throw PutStoreError.registerNotFound(id)
            }
            models.append(model)
        }
        let moving = models.filter { $0.putboardID != destinationID }
        guard !moving.isEmpty else {
            return models.map { RegisterSnapshot(model: $0) }
        }
        let movingIDs = moving.map(\.id)
        let destinationLatest = try latestOtherEntryTime(
            onPutboard: destinationID,
            excluding: movingIDs
        )
        let base = freshEntryBase(after: destinationLatest, now: date)
        for (index, model) in moving.enumerated() {
            model.putboardID = destinationID
            model.entryTime = base.addingTimeInterval(-Double(index) * entryStep)
            model.updatedAt = freshUpdatedAt(after: model.updatedAt, now: date)
            model.searchableText = RegisterSnapshot(model: model).searchableText
        }
        let evictedIDs: [UUID]
        if destinationID == PutboardIdentifiers.clipboardHistory {
            evictedIDs = try evictOverflowingHistory(at: date)
        } else {
            evictedIDs = []
        }
        let snapshots = moving.map { RegisterSnapshot(model: $0) }
        try saveOrRollback()
        cleanupImageExports(for: evictedIDs)
        return snapshots
    }

    func moveRegister(
        id: UUID,
        toPutboard destinationID: UUID,
        at date: Date
    ) throws -> RegisterSnapshot? {
        try moveRegisters(ids: [id], toPutboard: destinationID, at: date).first
    }

    @discardableResult
    func refreshEntryTime(
        id: UUID,
        at date: Date
    ) throws -> RegisterSnapshot? {
        guard let model = try fetchRegister(id: id) else { return nil }
        let latestOtherEntry = try latestOtherEntryTime(
            onPutboard: model.putboardID,
            excluding: [model.id]
        )
        model.entryTime = freshEntryBase(after: latestOtherEntry, now: date)
        model.updatedAt = freshUpdatedAt(after: model.updatedAt, now: date)
        try saveOrRollback()
        return RegisterSnapshot(model: model)
    }

    func trimClipboardHistory() throws {
        _ = try trimClipboardHistory(at: Date())
    }

    @discardableResult
    func trimClipboardHistory(at date: Date) throws -> [UUID] {
        let evicted = try evictOverflowingHistory(at: date)
        guard !evicted.isEmpty else { return [] }
        try saveOrRollback()
        cleanupImageExports(for: evicted)
        return evicted
    }

    /// Deletes canonical Clipboard History Registers in one save; custom Putboards stay intact.
    @discardableResult
    func clearClipboardHistory() throws -> Int {
        let all = try context.fetch(FetchDescriptor<Register>())
        let history = all.filter { $0.putboardID == PutboardIdentifiers.clipboardHistory }
        guard !history.isEmpty else { return 0 }
        let registerIDs = history.map(\.id)
        for model in history {
            context.delete(model)
        }
        try saveOrRollback()
        cleanupImageExports(for: registerIDs)
        return history.count
    }
}
