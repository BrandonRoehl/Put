import Foundation

@testable import Put

actor RefreshGate {
    private var started = false
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func hold() async {
        started = true
        for waiter in startWaiters {
            waiter.resume()
        }
        startWaiters.removeAll()
        await withCheckedContinuation { continuation in
            releaseWaiter = continuation
        }
    }

    func waitUntilHeld() async {
        guard !started else { return }
        await withCheckedContinuation { continuation in
            startWaiters.append(continuation)
        }
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

actor GatedProjectionConverter: ProjectionConverting {
    private let base = ProjectionConverter()
    private var pendingGate: RefreshGate?
    private var calls = 0

    func gateNextConversion(_ gate: RefreshGate) {
        pendingGate = gate
    }

    func convert(_ source: CanonicalProjectionSource) async throws -> ProjectionSnapshot {
        calls += 1
        if let gate = pendingGate {
            pendingGate = nil
            await gate.hold()
        }
        return try await base.convert(source)
    }

    func conversionCount() -> Int {
        calls
    }
}

nonisolated final class ExecutorProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Bool] = []

    func record(isMainThread: Bool) {
        lock.lock()
        defer { lock.unlock() }
        values.append(isMainThread)
    }

    var recorded: [Bool] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }
}

final class InstrumentedPutStore: PutStore {
    let base: any PutStore
    private(set) var canonicalSourceReads = 0
    var injectedCanonicalSourceError: Error?

    init(base: any PutStore) {
        self.base = base
    }

    func canonicalProjectionSource() throws -> CanonicalProjectionSource {
        canonicalSourceReads += 1
        if let injectedCanonicalSourceError {
            throw injectedCanonicalSourceError
        }
        return try base.canonicalProjectionSource()
    }

    func savePutboard(_ board: PutboardSnapshot) throws { try base.savePutboard(board) }
    func deletePutboard(id: UUID) throws { try base.deletePutboard(id: id) }
    func putboard(id: UUID) throws -> PutboardSnapshot? { try base.putboard(id: id) }
    func putboards() throws -> [PutboardSnapshot] { try base.putboards() }
    func createPutboard(
        name: String,
        color: PutboardPalette,
        at date: Date
    ) throws -> PutboardSnapshot {
        try base.createPutboard(name: name, color: color, at: date)
    }
    func renamePutboard(id: UUID, to name: String, at date: Date) throws -> PutboardSnapshot? {
        try base.renamePutboard(id: id, to: name, at: date)
    }
    func recolorPutboard(
        id: UUID,
        color: PutboardPalette,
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
    @discardableResult
    func deleteRegisters(ids: [UUID], accessible: Set<UUID>) throws -> Set<UUID> {
        try base.deleteRegisters(ids: ids, accessible: accessible)
    }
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
        at date: Date,
        accessible: Set<UUID>
    ) throws -> [UUID] {
        try base.moveRegisters(ids: ids, toPutboard: destinationID, at: date, accessible: accessible)
    }
    func refreshEntryTime(id: UUID, at date: Date) throws -> RegisterSnapshot? {
        try base.refreshEntryTime(id: id, at: date)
    }
    func setSetting(_ value: String, forKey key: String) throws {
        try base.setSetting(value, forKey: key)
    }
    func setting(forKey key: String) throws -> String? { try base.setting(forKey: key) }
    func setHistoryCapacity(_ count: Int) throws { try base.setHistoryCapacity(count) }
    func historyCapacity() throws -> Int { try base.historyCapacity() }
    func projectionSnapshot() throws -> ProjectionSnapshot { try base.projectionSnapshot() }
    func applyRemotePutboard(_ board: PutboardSnapshot) throws {
        try base.applyRemotePutboard(board)
    }
    func applyRemoteRegister(_ register: ProjectedRegisterSnapshot) throws {
        try base.applyRemoteRegister(register)
    }
    func applyRemoteHistoryCapacity(_ count: Int, updatedAt: Date?) throws {
        try base.applyRemoteHistoryCapacity(count, updatedAt: updatedAt)
    }
    func applyRemote(_ snapshot: ProjectionSnapshot) throws { try base.applyRemote(snapshot) }
    func trimClipboardHistory() throws { try base.trimClipboardHistory() }
    @discardableResult
    func trimClipboardHistory(at date: Date) throws -> [UUID] {
        try base.trimClipboardHistory(at: date)
    }
}
