import Foundation
import SwiftData

enum PutStoreError: Error, Equatable {
    case invalidHistoryCapacity(Int)
    case putboardNotFound(UUID)
    case registerNotFound(UUID)
}

/// Canonical local store seam. Capture and UI code write here, never to the projection.
protocol PutStore: AnyObject {
    func savePutboard(_ board: PutboardSnapshot) throws
    /// Deletes a custom Putboard safely, moving its Registers back to Clipboard History.
    func deletePutboard(id: UUID) throws
    func putboard(id: UUID) throws -> PutboardSnapshot?
    func putboards() throws -> [PutboardSnapshot]

    @discardableResult
    func createPutboard(
        name: String,
        color: PutboardPalette,
        at date: Date
    ) throws -> PutboardSnapshot
    func renamePutboard(id: UUID, to name: String, at date: Date) throws -> PutboardSnapshot?
    func recolorPutboard(
        id: UUID,
        color: PutboardPalette,
        at date: Date
    ) throws -> PutboardSnapshot?
    func reorderPutboards(_ orderedCustomIDs: [UUID], at date: Date) throws
    func deleteCustomPutboard(id: UUID, at date: Date) throws

    func saveRegister(_ register: RegisterSnapshot) throws
    func deleteRegister(id: UUID) throws
    /// Deletes every existing Register for the given IDs in one save-or-rollback.
    @discardableResult
    func deleteRegisters(ids: [UUID]) throws -> Int
    func register(id: UUID) throws -> RegisterSnapshot?
    func registers() throws -> [RegisterSnapshot]
    func moveRegister(
        id: UUID,
        toPutboard destinationID: UUID,
        at date: Date
    ) throws -> RegisterSnapshot?
    func moveRegisters(
        ids: [UUID],
        toPutboard destinationID: UUID,
        at date: Date
    ) throws -> [RegisterSnapshot]
    /// Refreshes a Register's entry time in its current Putboard so it enters at the front.
    func refreshEntryTime(
        id: UUID,
        at date: Date
    ) throws -> RegisterSnapshot?

    func setSetting(_ value: String, forKey key: String) throws
    func setting(forKey key: String) throws -> String?
    func setHistoryCapacity(_ count: Int) throws
    func historyCapacity() throws -> Int

    /// Only sync-eligible records and history capacity enter this snapshot.
    func projectionSnapshot() throws -> ProjectionSnapshot

    /// MainActor materialization of immutable canonical values for off-MainActor projection.
    func canonicalProjectionSource() throws -> CanonicalProjectionSource

    /// Idempotent remote application by stable ID, without capture rules or content dedupe.
    func applyRemotePutboard(_ board: PutboardSnapshot) throws
    func applyRemoteRegister(_ register: ProjectedRegisterSnapshot) throws
    func applyRemoteHistoryCapacity(_ count: Int, updatedAt: Date?) throws
    func applyRemote(_ snapshot: ProjectionSnapshot) throws

    /// Newest-entered Clipboard History Register used for consecutive duplicate coalescing.
    func newestClipboardHistoryRegister() throws -> RegisterSnapshot?
    /// Clipboard History Registers ordered newest-entered first.
    func clipboardHistoryRegisters() throws -> [RegisterSnapshot]
    /// Evicts oldest-entered Clipboard History Registers beyond history capacity.
    func trimClipboardHistory() throws
    @discardableResult
    func trimClipboardHistory(at date: Date) throws -> [UUID]

    /// Deletes every Register in Clipboard History while leaving custom Putboards untouched.
    /// Canonical deletions are the seam for #13 to propagate sync-eligible removals; local-only
    /// Registers on other devices stay untouched until sync merges remote state.
    @discardableResult
    func clearClipboardHistory() throws -> Int

    /// Number of Registers owned by one Putboard.
    func registerCount(onPutboard boardID: UUID) throws -> Int

    /// Lightweight ordered Register rows across accessible Putboards using
    /// Put's searchable-text rules. Newest-entered first with deterministic
    /// UUID tie-break; `limit` is applied after ordering and filtering.
    func registerSearchSnapshots(
        inPutboardIDs boardIDs: Set<UUID>,
        matching query: String,
        kind: RegisterKind?,
        limit: Int
    ) throws -> [RegisterSnapshot]

    /// Lightweight matching Registers across the given Putboards. Storage-backed
    /// implementations use one predicate query instead of materializing every Register.
    func registerMatches(
        inPutboardIDs boardIDs: Set<UUID>,
        matching query: String?,
        kind: RegisterKind?
    ) throws -> [RegisterSnapshot]
}

extension PutStore {
    func newestClipboardHistoryRegister() throws -> RegisterSnapshot? {
        try clipboardHistoryRegisters().first
    }

    func clipboardHistoryRegisters() throws -> [RegisterSnapshot] {
        try registers(onPutboard: PutboardIdentifiers.clipboardHistory)
    }

    func trimClipboardHistory() throws {
        _ = try trimClipboardHistory(at: Date())
    }

    func trimClipboardHistory(at date: Date) throws -> [UUID] {
        let capacity = max(0, try historyCapacity())
        let history = try clipboardHistoryRegisters()
        guard history.count > capacity else { return [] }
        let evicted = Array(history.dropFirst(capacity))
        for register in evicted {
            try deleteRegister(id: register.id)
        }
        return evicted.map(\.id)
    }

    /// Default implementation for stores that do not provide a bulk delete.
    @discardableResult
    func clearClipboardHistory() throws -> Int {
        let history = try clipboardHistoryRegisters()
        for register in history {
            try deleteRegister(id: register.id)
        }
        return history.count
    }

    func renamePutboard(id: UUID, to name: String) throws -> PutboardSnapshot? {
        try renamePutboard(id: id, to: name, at: Date())
    }

    func recolorPutboard(id: UUID, color: PutboardPalette) throws -> PutboardSnapshot? {
        try recolorPutboard(id: id, color: color, at: Date())
    }

    func deleteCustomPutboard(id: UUID) throws {
        try deleteCustomPutboard(id: id, at: Date())
    }

    func moveRegister(
        id: UUID,
        toPutboard destinationID: UUID
    ) throws -> RegisterSnapshot? {
        try moveRegister(id: id, toPutboard: destinationID, at: Date())
    }

    func moveRegisters(
        ids: [UUID],
        toPutboard destinationID: UUID
    ) throws -> [RegisterSnapshot] {
        try moveRegisters(ids: ids, toPutboard: destinationID, at: Date())
    }

}
