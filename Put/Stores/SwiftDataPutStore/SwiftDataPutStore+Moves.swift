import Foundation
import SwiftData

extension SwiftDataPutStore {
    @discardableResult
    func moveRegisters(
        ids: [UUID],
        toRegisterBin destinationID: UUID,
        at date: Date,
        accessible: Set<UUID>
    ) throws -> [UUID] {
        guard accessible.contains(destinationID) else {
            throw RegisterBinAccessError.inaccessibleRegisterBin(destinationID)
        }
        try requireRegisterBinExists(destinationID)
        let rows = try mutationModels(ids: ids, accessible: accessible)
        var byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
        var seen = Set<UUID>()
        var moving: [Register] = []
        for id in ids where seen.insert(id).inserted {
            guard let model = byID.removeValue(forKey: id) else {
                throw PutStoreError.registerNotFound(id)
            }
            if model.registerBinID != destinationID { moving.append(model) }
        }
        guard !moving.isEmpty else { return [] }
        return try applyMove(moving, to: destinationID, at: date)
    }

    private func applyMove(_ moving: [Register], to destinationID: UUID, at date: Date) throws -> [UUID] {
        let movingIDs = moving.map(\.id)
        let destinationLatest = try latestOtherEntryTime(
            onRegisterBin: destinationID,
            excluding: movingIDs
        )
        let base = freshEntryBase(after: destinationLatest, now: date)
        for (index, model) in moving.enumerated() {
            model.registerBinID = destinationID
            model.entryTime = base.addingTimeInterval(-Double(index) * entryStep)
            model.updatedAt = freshUpdatedAt(after: model.updatedAt, now: date)
            model.searchableText = RegisterSnapshot(model: model).searchableText
        }
        let evictedIDs: [UUID]
        if destinationID == RegisterBinIdentifiers.clipboardHistory {
            evictedIDs = try evictOverflowingHistory(at: date)
        } else {
            evictedIDs = []
        }
        try saveOrRollback()
        cleanupImageExports(for: evictedIDs)
        return movingIDs
    }

    func moveRegister(
        id: UUID,
        toRegisterBin destinationID: UUID,
        at date: Date
    ) throws -> RegisterSnapshot? {
        try requireRegisterBinExists(destinationID)
        guard let model = try fetchRegister(id: id) else { throw PutStoreError.registerNotFound(id) }
        if model.registerBinID != destinationID {
            _ = try applyMove([model], to: destinationID, at: date)
        }
        return RegisterSnapshot(model: model)
    }

    @discardableResult
    func refreshEntryTime(
        id: UUID,
        at date: Date
    ) throws -> RegisterSnapshot? {
        guard let model = try fetchRegister(id: id) else { return nil }
        let latestOtherEntry = try latestOtherEntryTime(
            onRegisterBin: model.registerBinID,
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

    /// Deletes canonical Clipboard History Registers in one save; custom RegisterBins stay intact.
    @discardableResult
    func clearClipboardHistory() throws -> Int {
        let all = try context.fetch(FetchDescriptor<Register>())
        let history = all.filter { $0.registerBinID == RegisterBinIdentifiers.clipboardHistory }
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
