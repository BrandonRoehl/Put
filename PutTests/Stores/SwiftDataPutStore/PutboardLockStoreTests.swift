import Foundation
import Testing

@testable import Put

struct PutboardLockStoreTests {
    @Test func lockedPutboardStorageIsDeviceLocalAndRemovesEntriesOnDelete() throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let boardID = StorageFixtures.customBoardID
        let boardsBefore = try store.putboards()
        let projectionBefore = try store.projectionSnapshot()

        #expect(try store.lockedPutboardIDs().isEmpty)
        try store.setLockedPutboardIDs([boardID])
        #expect(try store.lockedPutboardIDs() == [boardID])
        #expect(try store.isPutboardLocked(boardID))
        #expect(try store.putboards() == boardsBefore)
        #expect(try store.projectionSnapshot() == projectionBefore)

        try store.addLockedPutboardID(StorageFixtures.historyRegisterID)
        #expect(
            try store.lockedPutboardIDs()
                == [boardID, StorageFixtures.historyRegisterID]
        )
        try store.removeLockedPutboardID(StorageFixtures.historyRegisterID)
        #expect(try store.lockedPutboardIDs() == [boardID])

        // Malformed device-local setting decodes as empty rather than crashing.
        try store.setSetting("not json", forKey: PutboardSettingKeys.lockedPutboardIDs)
        #expect(try store.lockedPutboardIDs().isEmpty)

        try store.setLockedPutboardIDs([boardID])
        try store.deleteCustomPutboard(
            id: boardID,
            at: StorageFixtures.timestamp.addingTimeInterval(10)
        )
        #expect(try store.putboard(id: boardID) == nil)
        #expect(try store.lockedPutboardIDs().isEmpty)
        #expect(try store.projectionSnapshot().putboards.allSatisfy { $0.id != boardID })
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
            try store.setLockedPutboardIDs([boardID])
        }

        let reopened = try SwiftDataPutStore(configuration: configuration)
        #expect(try reopened.lockedPutboardIDs() == [boardID])
        #expect(try reopened.putboard(id: boardID)?.name == "Work")
        #expect(
            Set(CanonicalSchema.schema.entities.map(\.name)) == [
                "AppSetting", "Putboard", "Register",
            ]
        )
        #expect(
            Set(ProjectionSchema.schema.entities.map(\.name)) == [
                "ProjectedHistoryCapacity", "ProjectedPutboard", "ProjectedRegister",
            ]
        )
    }
}
