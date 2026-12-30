import Foundation
import Testing

@testable import Put

struct RegisterBinLockStoreTests {
    @Test func lockedRegisterBinStorageIsDeviceLocalAndRemovesEntriesOnDelete() throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let boardID = StorageFixtures.customBoardID
        let boardsBefore = try store.registerBins()
        let projectionBefore = try store.projectionSnapshot()

        #expect(try store.lockedRegisterBinIDs().isEmpty)
        try store.setLockedRegisterBinIDs([boardID])
        #expect(try store.lockedRegisterBinIDs() == [boardID])
        #expect(try store.isRegisterBinLocked(boardID))
        #expect(try store.registerBins() == boardsBefore)
        #expect(try store.projectionSnapshot() == projectionBefore)

        try store.addLockedRegisterBinID(StorageFixtures.historyRegisterID)
        #expect(
            try store.lockedRegisterBinIDs()
                == [boardID, StorageFixtures.historyRegisterID]
        )
        try store.removeLockedRegisterBinID(StorageFixtures.historyRegisterID)
        #expect(try store.lockedRegisterBinIDs() == [boardID])

        // Malformed device-local setting decodes as empty rather than crashing.
        try store.setSetting("not json", forKey: RegisterBinSettingKeys.lockedRegisterBinIDs)
        #expect(try store.lockedRegisterBinIDs().isEmpty)

        try store.setLockedRegisterBinIDs([boardID])
        try store.deleteCustomRegisterBin(
            id: boardID,
            at: StorageFixtures.timestamp.addingTimeInterval(10)
        )
        #expect(try store.registerBin(id: boardID) == nil)
        #expect(try store.lockedRegisterBinIDs().isEmpty)
        #expect(try store.projectionSnapshot().registerBins.allSatisfy { $0.id != boardID })
    }

    @Test func lockStorageSurvivesAReopenedStoreWithoutSchemaChanges() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PutLockStore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("canonical.store")
        let configuration = PutStoreConfiguration.canonical(url: url)
        let boardID = StorageFixtures.customBoardID

        do {
            let store = try SwiftDataPutStore(configuration: configuration)
            try StorageFixtures.seed(store)
            try store.setLockedRegisterBinIDs([boardID])
        }

        let reopened = try SwiftDataPutStore(configuration: configuration)
        #expect(try reopened.lockedRegisterBinIDs() == [boardID])
        #expect(try reopened.registerBin(id: boardID)?.name == "Work")
        #expect(
            Set(CanonicalSchema.schema.entities.map(\.name)) == [
                "AppSetting", "RegisterBin", "Register",
            ]
        )
        #expect(
            Set(ProjectionSchema.schema.entities.map(\.name)) == [
                "ProjectedHistoryCapacity", "ProjectedRegisterBin", "ProjectedRegister",
            ]
        )
    }
}
