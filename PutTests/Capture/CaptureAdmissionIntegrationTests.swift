import Foundation
import Testing

@testable import Put

private enum TrimDependencyError: Error {
    case trimMustNotBeCalled
}

private final class TrimThrowingPutStore: PutStore {
    let base: any PutStore
    private(set) var newestReadCount = 0
    private(set) var fullHistoryReadCount = 0

    init(base: any PutStore) {
        self.base = base
    }

    func newestClipboardHistoryRegister() throws -> RegisterSnapshot? {
        newestReadCount += 1
        return try base.newestClipboardHistoryRegister()
    }

    func clipboardHistoryRegisters() throws -> [RegisterSnapshot] {
        fullHistoryReadCount += 1
        return try base.clipboardHistoryRegisters()
    }

    func saveRegisterBin(_ board: RegisterBinSnapshot) throws { try base.saveRegisterBin(board) }
    func deleteRegisterBin(id: UUID) throws { try base.deleteRegisterBin(id: id) }
    func registerBin(id: UUID) throws -> RegisterBinSnapshot? { try base.registerBin(id: id) }
    func registerBins() throws -> [RegisterBinSnapshot] { try base.registerBins() }
    func createRegisterBin(
        name: String,
        color: RegisterBinPalette,
        at date: Date
    ) throws -> RegisterBinSnapshot {
        try base.createRegisterBin(name: name, color: color, at: date)
    }
    func renameRegisterBin(id: UUID, to name: String, at date: Date) throws -> RegisterBinSnapshot? {
        try base.renameRegisterBin(id: id, to: name, at: date)
    }
    func recolorRegisterBin(
        id: UUID,
        color: RegisterBinPalette,
        at date: Date
    ) throws -> RegisterBinSnapshot? {
        try base.recolorRegisterBin(id: id, color: color, at: date)
    }
    func reorderRegisterBins(_ orderedCustomIDs: [UUID], at date: Date) throws {
        try base.reorderRegisterBins(orderedCustomIDs, at: date)
    }
    func deleteCustomRegisterBin(id: UUID, at date: Date) throws {
        try base.deleteCustomRegisterBin(id: id, at: date)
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
        toRegisterBin destinationID: UUID,
        at date: Date
    ) throws -> RegisterSnapshot? {
        try base.moveRegister(id: id, toRegisterBin: destinationID, at: date)
    }
    func moveRegisters(
        ids: [UUID],
        toRegisterBin destinationID: UUID,
        at date: Date,
        accessible: Set<UUID>
    ) throws -> [UUID] {
        try base.moveRegisters(ids: ids, toRegisterBin: destinationID, at: date, accessible: accessible)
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
    func canonicalProjectionSource() throws -> CanonicalProjectionSource {
        try base.canonicalProjectionSource()
    }
    func applyRemoteRegisterBin(_ board: RegisterBinSnapshot) throws {
        try base.applyRemoteRegisterBin(board)
    }
    func applyRemoteRegister(_ register: ProjectedRegisterSnapshot) throws {
        try base.applyRemoteRegister(register)
    }
    func applyRemoteHistoryCapacity(_ count: Int, updatedAt: Date?) throws {
        try base.applyRemoteHistoryCapacity(count, updatedAt: updatedAt)
    }
    func applyRemote(_ snapshot: ProjectionSnapshot) throws { try base.applyRemote(snapshot) }
    func trimClipboardHistory() throws { throw TrimDependencyError.trimMustNotBeCalled }
    func trimClipboardHistory(at date: Date) throws -> [UUID] {
        throw TrimDependencyError.trimMustNotBeCalled
    }
}

struct CaptureAdmissionIntegrationTests {
    private let base = CaptureTestSupport.baseTime

    @Test func captureAndCoalescingCompleteWithoutCallingTrim() async throws {
        let canonical = try StorageFixtures.makeStore()
        try canonical.saveRegisterBin(.clipboardHistory(updatedAt: base))
        try canonical.setSetting("1", forKey: HistoryCapacity.settingKey)
        let store = TrimThrowingPutStore(base: canonical)
        let harness = try FileCaptureHarness(storageMode: .reference, store: store)

        let capture = await harness.copySnapshot(.plainText("A"), at: base)
        let registerID = try #require(capture?.registerID)
        #expect(capture == .captured(registerID))
        #expect(try canonical.clipboardHistoryRegisters().map(\.text) == ["A"])

        let coalesced = await harness.copySnapshot(
            .plainText("A"),
            at: base.addingTimeInterval(30),
            app: CaptureTestSupport.notes
        )
        #expect(coalesced == .coalesced(registerID))
        let refreshed = try #require(try canonical.register(id: registerID))
        #expect(refreshed.captureTime == base.addingTimeInterval(30))
        #expect(refreshed.entryTime == base.addingTimeInterval(30))
        #expect(refreshed.updatedAt == base.addingTimeInterval(30))
        #expect(refreshed.sourceAppBundleID == "com.apple.Notes")
        #expect(try StorageFixtures.persistedRegisters(of: canonical).count == 1)
    }

    @Test func captureCoalescingReadsOnlyTheNewestHistoryRegister() async throws {
        let canonical = try StorageFixtures.makeStore()
        try canonical.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let store = TrimThrowingPutStore(base: canonical)
        let harness = try FileCaptureHarness(storageMode: .reference, store: store)

        let first = await harness.copySnapshot(.plainText("A"), at: base)
        let registerID = try #require(first?.registerID)
        let second = await harness.copySnapshot(
            .plainText("A"),
            at: base.addingTimeInterval(30)
        )

        #expect(second == .coalesced(registerID))
        #expect(store.newestReadCount == 2)
        #expect(store.fullHistoryReadCount == 0)
    }

    @Test func coalescingCaptureAppliesCapacityInSameAdmission() async throws {
        let harness = try CaptureHarness()
        let aID = try #require((await harness.copy("A", at: base))?.registerID)
        _ = await harness.copy("B", at: base.addingTimeInterval(1))
        let cID = try #require(
            (await harness.copy("C", at: base.addingTimeInterval(2)))?.registerID
        )
        try harness.store.setSetting("2", forKey: HistoryCapacity.settingKey)

        let outcome = await harness.copy(
            "C",
            at: base.addingTimeInterval(30),
            app: CaptureTestSupport.notes
        )

        #expect(outcome == .coalesced(cID))
        let history = try harness.store.clipboardHistoryRegisters()
        #expect(history.map(\.id) == [cID, history[1].id])
        #expect(history.map(\.text) == ["C", "B"])
        let newest = try #require(history.first)
        #expect(newest.captureTime == base.addingTimeInterval(30))
        #expect(newest.entryTime == base.addingTimeInterval(30))
        #expect(newest.updatedAt == base.addingTimeInterval(30))
        #expect(newest.sourceAppName == "Notes")
        #expect(try harness.store.register(id: aID) == nil)
        let persisted = try StorageFixtures.persistedRegisters(of: harness.store)
        #expect(persisted.map(\.text) == ["C", "B"])
    }

    @Test func captureOverflowEvictsOldestAndLeavesCustomRegisterBinsUntouched() async throws {
        let harness = try CaptureHarness()
        let custom = try harness.store.createRegisterBin(name: "Keep", color: .purple, at: base)
        try harness.store.setSetting("2", forKey: HistoryCapacity.settingKey)
        for index in 0..<3 {
            try harness.store.saveRegister(
                RegisterSnapshot(
                    id: UUID(),
                    registerBinID: custom.id,
                    kind: .text,
                    text: "custom \(index)",
                    isSyncEligible: true,
                    captureTime: base,
                    entryTime: base.addingTimeInterval(Double(index)),
                    updatedAt: base
                )
            )
        }
        let old = try #require((await harness.copy("Old", at: base))?.registerID)
        let keep = try #require(
            (await harness.copy("Keep", at: base.addingTimeInterval(1)))?.registerID
        )
        let newest = try #require(
            (await harness.copy("Newest", at: base.addingTimeInterval(2)))?.registerID
        )

        #expect(
            try StorageFixtures.persistedRegisters(of: harness.store)
                .filter { $0.registerBinID == RegisterBinIdentifiers.clipboardHistory }
                .map(\.id) == [newest, keep]
        )
        #expect(try harness.store.register(id: old) == nil)
        #expect(try harness.store.registers(onRegisterBin: custom.id).count == 3)
    }
}
