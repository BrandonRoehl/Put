import Foundation
import SwiftData

/// Canonical local SwiftData store. Never configured with CloudKit.
@MainActor
final class SwiftDataPutStore: PutStore {
    let container: ModelContainer
    let context: ModelContext

    init(container: ModelContainer) {
        self.container = container
        self.context = ModelContext(container)
    }

    convenience init(configuration: ModelConfiguration) throws {
        let container = try ModelContainer(
            for: CanonicalSchema.schema,
            configurations: [configuration]
        )
        self.init(container: container)
    }

    // MARK: - Putboards

    func savePutboard(_ board: PutboardSnapshot) throws {
        if let model = try fetchPutboard(id: board.id) {
            apply(board, to: model)
        } else {
            let model = Putboard(id: board.id)
            apply(board, to: model)
            context.insert(model)
        }
        try context.save()
    }

    func deletePutboard(id: UUID) throws {
        try deleteCustomPutboard(id: id, at: Date())
    }

    func putboard(id: UUID) throws -> PutboardSnapshot? {
        try fetchPutboard(id: id).map(PutboardSnapshot.init(model:))
    }

    func putboards() throws -> [PutboardSnapshot] {
        try context.fetch(FetchDescriptor<Putboard>())
            .map(PutboardSnapshot.init(model:))
            .sorted(by: StorageSnapshotSorting.boards)
    }

    // MARK: - Registers

    func saveRegister(_ register: RegisterSnapshot) throws {
        var normalized = register
        if normalized.putboardID == nil {
            normalized.putboardID = PutboardIdentifiers.clipboardHistory
        }
        if let model = try fetchRegister(id: normalized.id) {
            apply(normalized, to: model)
        } else {
            let model = Register(id: normalized.id)
            apply(normalized, to: model)
            context.insert(model)
        }
        try context.save()
    }

    func deleteRegister(id: UUID) throws {
        guard let model = try fetchRegister(id: id) else { return }
        context.delete(model)
        try context.save()
    }

    func register(id: UUID) throws -> RegisterSnapshot? {
        try fetchRegister(id: id).map(RegisterSnapshot.init(model:))
    }

    func registers() throws -> [RegisterSnapshot] {
        try context.fetch(FetchDescriptor<Register>())
            .map(RegisterSnapshot.init(model:))
            .sorted(by: StorageSnapshotSorting.registers)
    }

    func registers(onPutboard boardID: UUID) throws -> [RegisterSnapshot] {
        try fetchRegisterModels(onPutboard: boardID)
            .map(RegisterSnapshot.init(model:))
            .sorted(by: StorageSnapshotSorting.registers)
    }

    func fetchRegisterModels(onPutboard boardID: UUID) throws -> [Register] {
        let target: UUID? = boardID
        let descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { $0.putboardID == target }
        )
        return try context.fetch(descriptor)
    }

    // MARK: - Settings

    func setSetting(_ value: String, forKey key: String) throws {
        try setSettings([key: value])
    }

    func setSettings(_ values: [String: String]) throws {
        let now = Date()
        for (key, value) in values {
            if let model = try fetchSetting(key: key) {
                model.value = value
                model.updatedAt = now
            } else {
                context.insert(AppSetting(key: key, value: value, updatedAt: now))
            }
        }
        try saveOrRollback()
    }

    func setting(forKey key: String) throws -> String? {
        try fetchSetting(key: key)?.value
    }

    func setHistoryCapacity(_ count: Int) throws {
        guard HistoryCapacity.isAllowed(count) else {
            throw PutStoreError.invalidHistoryCapacity(count)
        }
        try setSetting(String(count), forKey: HistoryCapacity.settingKey)
        _ = try trimClipboardHistory(at: Date())
    }

    func historyCapacity() throws -> Int {
        guard let raw = try setting(forKey: HistoryCapacity.settingKey), let count = Int(raw) else {
            return HistoryCapacity.defaultCount
        }
        return HistoryCapacity.validated(count)
    }

    // MARK: - Projection source

    func projectionSnapshot() throws -> ProjectionSnapshot {
        let boards = try putboards()
        let registers = try registers()
            .filter(\.isProjectionEligible)
            .map(ProjectedRegisterSnapshot.init(canonical:))
            .sorted(by: StorageSnapshotSorting.projectedRegisters)
        let capacity = try historyCapacity()
        let capacityUpdatedAt = try fetchSetting(key: HistoryCapacity.settingKey)?.updatedAt
        return ProjectionSnapshot(
            putboards: boards,
            registers: registers,
            historyCapacity: capacity,
            historyCapacityUpdatedAt: capacityUpdatedAt
        )
    }

    // MARK: - Remote projection application

    func applyRemotePutboard(_ board: PutboardSnapshot) throws {
        if let model = try fetchPutboard(id: board.id) {
            apply(board, to: model)
        } else {
            let model = Putboard(id: board.id)
            apply(board, to: model)
            context.insert(model)
        }
        try context.save()
    }

    func applyRemoteRegister(_ register: ProjectedRegisterSnapshot) throws {
        let target: Register
        if let model = try fetchRegister(id: register.id) {
            target = model
        } else {
            target = Register(id: register.id)
            context.insert(target)
        }
        target.putboardID = register.putboardID ?? PutboardIdentifiers.clipboardHistory
        target.kindRawValue = register.kind.rawValue
        target.text = register.text
        target.sourceAppBundleID = nil
        target.sourceAppName = nil
        target.snapshotPayload = nil
        target.localPayload = nil
        target.localMetadataPayload = nil
        target.isSyncEligible = true
        target.captureTime = register.captureTime
        target.entryTime = register.entryTime
        target.updatedAt = register.updatedAt
        try context.save()
    }

    func applyRemoteHistoryCapacity(_ count: Int, updatedAt: Date?) throws {
        // Remote values come from another device or store; ignore disallowed counts
        // instead of persisting garbage or resetting the user's local choice.
        guard HistoryCapacity.isAllowed(count) else { return }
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
        try context.save()
        _ = try trimClipboardHistory(at: Date())
    }

    func applyRemote(_ snapshot: ProjectionSnapshot) throws {
        for board in ProjectionSnapshotDeduplication.uniquePutboards(snapshot.putboards) {
            try applyRemotePutboard(board)
        }
        for register in ProjectionSnapshotDeduplication.uniqueRegisters(snapshot.registers) {
            try applyRemoteRegister(register)
        }
        try applyRemoteHistoryCapacity(
            snapshot.historyCapacity,
            updatedAt: snapshot.historyCapacityUpdatedAt
        )
        _ = try trimClipboardHistory(at: Date())
    }
}
