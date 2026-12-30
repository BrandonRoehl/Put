import Foundation
import Testing

@testable import Put

private enum BulkDeleteSaveError: Error, Equatable {
    case failed
}

/// `@unchecked Sendable` invariant: all mutable state is guarded by `lock`.
nonisolated final class BulkDeleteImageExportSpy: ImageExportMaintaining, @unchecked Sendable {
    private let lock = NSLock()
    private var removedBatches: [[UUID]] = []

    func recordPasteboardSnapshot(_ snapshot: PasteboardSnapshot) {}

    func removeExports(for registerIDs: [UUID]) {
        lock.withLock { removedBatches.append(registerIDs) }
    }

    func sweepOrphanExports(keeping registerIDs: Set<UUID>) {}

    var removed: [[UUID]] {
        lock.withLock { removedBatches }
    }
}

struct BulkDeleteTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func makeStore(
        imageExportMaintenance: (any ImageExportMaintaining)? = nil
    ) throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore(
            imageExportMaintenance: imageExportMaintenance
        )
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        return store
    }

    private func saveText(
        _ text: String,
        on boardID: UUID,
        offset: Double,
        in store: SwiftDataPutStore
    ) throws -> RegisterSnapshot {
        let date = base.addingTimeInterval(offset)
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: boardID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
        try store.saveRegister(register)
        return register
    }

    @Test func deleteRegistersDeletesAllExistingInOneSaveAndIgnoresMissingIDs() throws {
        let spy = BulkDeleteImageExportSpy()
        let store = try makeStore(imageExportMaintenance: spy)
        let custom = try store.createRegisterBin(name: "Custom", color: .blue, at: base)
        let first = try saveText("First", on: historyID, offset: 0, in: store)
        let second = try saveText("Second", on: historyID, offset: 1, in: store)
        let third = try saveText("Third", on: historyID, offset: 2, in: store)
        let untouched = try saveText("Custom", on: custom.id, offset: 3, in: store)
        let missingID = UUID()

        let deletedIDs = try store.deleteRegisters(
            ids: [first.id, missingID, third.id, first.id], accessible: [historyID]
        )

        #expect(deletedIDs == [first.id, third.id])
        #expect(try store.register(id: first.id) == nil)
        #expect(try store.register(id: second.id) == second)
        #expect(try store.register(id: third.id) == nil)
        #expect(try store.register(id: untouched.id) == untouched)
        #expect(try store.register(id: missingID) == nil)
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [second.id])
        #expect(try store.registers(onRegisterBin: custom.id).map(\.id) == [untouched.id])

        let persisted = try StorageFixtures.persistedRegisters(of: store)
        #expect(persisted == (try store.registers()))
        #expect(Set(persisted.map(\.id)) == [second.id, untouched.id])
        #expect(spy.removed.count == 1)
        #expect(Set(spy.removed[0]) == Set([first.id, third.id]))

        #expect(try store.deleteRegisters(ids: [missingID], accessible: [historyID]).isEmpty)
        #expect(spy.removed.count == 1)
    }

    @Test func deleteRegistersFailureRollsBackEveryDeletionAndSkipsCleanup() throws {
        let spy = BulkDeleteImageExportSpy()
        let store = try makeStore(imageExportMaintenance: spy)
        let first = try saveText("First", on: historyID, offset: 0, in: store)
        let second = try saveText("Second", on: historyID, offset: 1, in: store)
        let third = try saveText("Third", on: historyID, offset: 2, in: store)
        let persistedBefore = try StorageFixtures.persistedRegisters(of: store)
        let inMemoryBefore = try store.registers()
        store.injectedSaveFailure = BulkDeleteSaveError.failed

        #expect(throws: BulkDeleteSaveError.failed) {
            try store.deleteRegisters(ids: [first.id, second.id, third.id], accessible: [historyID])
        }

        #expect(store.injectedSaveFailure == nil)
        #expect(try store.register(id: first.id) == first)
        #expect(try store.register(id: second.id) == second)
        #expect(try store.register(id: third.id) == third)
        #expect(try store.registers() == inMemoryBefore)
        #expect(try StorageFixtures.persistedRegisters(of: store) == persistedBefore)
        #expect(spy.removed.isEmpty)
    }

    @Test func deleteRegistersSuccessMatchesSingleDeleteCleanupAndPersistedState() throws {
        let store = try makeStore()
        let first = try saveText("First", on: historyID, offset: 0, in: store)
        let second = try saveText("Second", on: historyID, offset: 1, in: store)

        try store.deleteRegisters(ids: [first.id, second.id], accessible: [historyID])

        #expect(try store.registers().isEmpty)
        #expect(try StorageFixtures.persistedRegisters(of: store).isEmpty)
        #expect(try store.registerBin(id: historyID) != nil)
    }
}
