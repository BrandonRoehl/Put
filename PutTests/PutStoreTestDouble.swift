import Foundation

@testable import Put

enum PutStoreTestDoubleError: Error {
    case failed
}

/// Wraps a real PutStore so tests can inject setting-write failures and
/// override the reported history capacity without duplicating storage logic.
@MainActor
final class ConfigurablePutStore: PutStore {
    let base: any PutStore
    var failingSettingKeys: Set<String> = []
    var failHistoryCapacity = false
    var failTrim = false
    var failClear = false
    var historyCapacityOverride: Int?

    init(base: any PutStore) {
        self.base = base
    }

    func savePutboard(_ board: PutboardSnapshot) throws { try base.savePutboard(board) }
    func deletePutboard(id: UUID) throws { try base.deletePutboard(id: id) }
    func putboard(id: UUID) throws -> PutboardSnapshot? { try base.putboard(id: id) }
    func putboards() throws -> [PutboardSnapshot] { try base.putboards() }

    func createPutboard(
        name: String,
        color: PutboardColor,
        at date: Date
    ) throws -> PutboardSnapshot {
        try base.createPutboard(name: name, color: color, at: date)
    }

    func renamePutboard(id: UUID, to name: String, at date: Date) throws -> PutboardSnapshot? {
        try base.renamePutboard(id: id, to: name, at: date)
    }

    func recolorPutboard(
        id: UUID,
        color: PutboardColor,
        at date: Date
    ) throws -> PutboardSnapshot? {
        try base.recolorPutboard(id: id, color: color, at: date)
    }

    func reorderPutboards(_ orderedCustomIDs: [UUID], at date: Date) throws {
        try base.reorderPutboards(orderedCustomIDs, at: date)
    }

    func deleteCustomPutboard(id: UUID, at date: Date) throws {
        try base.deleteCustomPutboard(id: id, at: date)
    }

    func saveRegister(_ register: RegisterSnapshot) throws {
        try base.saveRegister(register)
    }

    func deleteRegister(id: UUID) throws { try base.deleteRegister(id: id) }
    func register(id: UUID) throws -> RegisterSnapshot? { try base.register(id: id) }
    func registers() throws -> [RegisterSnapshot] { try base.registers() }

    func moveRegister(
        id: UUID,
        toPutboard destinationID: UUID,
        at date: Date
    ) throws -> RegisterSnapshot? {
        try base.moveRegister(id: id, toPutboard: destinationID, at: date)
    }

    func moveRegisters(
        ids: [UUID],
        toPutboard destinationID: UUID,
        at date: Date
    ) throws -> [RegisterSnapshot] {
        try base.moveRegisters(ids: ids, toPutboard: destinationID, at: date)
    }

    func setSetting(_ value: String, forKey key: String) throws {
        if failingSettingKeys.contains(key) {
            throw PutStoreTestDoubleError.failed
        }
        try base.setSetting(value, forKey: key)
    }

    func setSettings(_ values: [String: String]) throws {
        if values.keys.contains(where: { failingSettingKeys.contains($0) }) {
            throw PutStoreTestDoubleError.failed
        }
        try base.setSettings(values)
    }

    func setting(forKey key: String) throws -> String? {
        try base.setting(forKey: key)
    }

    func setHistoryCapacity(_ count: Int) throws {
        if failHistoryCapacity {
            throw PutStoreTestDoubleError.failed
        }
        try base.setHistoryCapacity(count)
    }

    func historyCapacity() throws -> Int {
        if let historyCapacityOverride {
            return historyCapacityOverride
        }
        return try base.historyCapacity()
    }

    func projectionSnapshot() throws -> ProjectionSnapshot {
        try base.projectionSnapshot()
    }

    func applyRemotePutboard(_ board: PutboardSnapshot) throws {
        try base.applyRemotePutboard(board)
    }

    func applyRemoteRegister(_ register: ProjectedRegisterSnapshot) throws {
        try base.applyRemoteRegister(register)
    }

    func applyRemoteHistoryCapacity(_ count: Int, updatedAt: Date?) throws {
        try base.applyRemoteHistoryCapacity(count, updatedAt: updatedAt)
    }

    func applyRemote(_ snapshot: ProjectionSnapshot) throws {
        try base.applyRemote(snapshot)
    }

    func trimClipboardHistory() throws {
        if failTrim {
            throw PutStoreTestDoubleError.failed
        }
        try base.trimClipboardHistory()
    }

    func trimClipboardHistory(at date: Date) throws -> [UUID] {
        if failTrim {
            throw PutStoreTestDoubleError.failed
        }
        return try base.trimClipboardHistory(at: date)
    }

    @discardableResult
    func clearClipboardHistory() throws -> Int {
        if failClear {
            throw PutStoreTestDoubleError.failed
        }
        return try base.clearClipboardHistory()
    }
}
