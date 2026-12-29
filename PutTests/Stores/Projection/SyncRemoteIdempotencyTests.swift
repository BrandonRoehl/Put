import Foundation
import SwiftData
import Testing

@testable import Put

struct SyncRemoteIdempotencyTests {
    private let base = SyncRemoteFixtures.base

    @Test func completeSnapshotApplicationIsIdempotentByStableID() throws {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        let board = SyncRemoteFixtures.board(name: "Idempotent")
        let first = SyncRemoteFixtures.register(
            owner: board.id,
            text: "same",
            at: base.addingTimeInterval(1)
        )
        let second = SyncRemoteFixtures.register(
            owner: board.id,
            text: "same",
            at: base.addingTimeInterval(1)
        )
        let snapshot = ProjectionSnapshot(
            putboards: [board],
            registers: [first, second],
            historyCapacity: 10_000,
            historyCapacityUpdatedAt: base.addingTimeInterval(2)
        )

        try store.applyRemote(snapshot)
        try store.applyRemote(snapshot)

        #expect(try store.putboards().filter { $0.id == board.id }.count == 1)
        #expect(try store.registers().filter { $0.id == first.id }.count == 1)
        #expect(try store.registers().filter { $0.id == second.id }.count == 1)
        #expect(try store.registers().count == 2)
        #expect(try store.registers().allSatisfy { $0.text == "same" })
        let settingCount = try ModelContext(store.container)
            .fetch(FetchDescriptor<AppSetting>())
            .filter { $0.key == HistoryCapacity.settingKey }
            .count
        #expect(settingCount == 1)
        #expect(
            try SyncRemoteFixtures.persistedCapacityUpdatedAt(of: store)
                == base.addingTimeInterval(2)
        )

        let updatedBoard = PutboardSnapshot(
            id: board.id,
            name: "Renamed",
            colorName: PutboardPalette.red.rawValue,
            orderIndex: 4,
            updatedAt: base.addingTimeInterval(10)
        )
        let updatedRegister = ProjectedRegisterSnapshot(
            id: first.id,
            putboardID: PutboardIdentifiers.clipboardHistory,
            kind: .link,
            text: "https://updated.example",
            captureTime: base.addingTimeInterval(20),
            entryTime: base.addingTimeInterval(21),
            updatedAt: base.addingTimeInterval(22)
        )
        let updateSnapshot = ProjectionSnapshot(
            putboards: [updatedBoard],
            registers: [updatedRegister],
            historyCapacity: 100,
            historyCapacityUpdatedAt: base.addingTimeInterval(23)
        )
        try store.applyRemote(updateSnapshot)
        try store.applyRemote(updateSnapshot)

        #expect(try store.putboard(id: board.id) == updatedBoard)
        let saved = try #require(try store.register(id: first.id))
        #expect(saved.putboardID == PutboardIdentifiers.clipboardHistory)
        #expect(saved.kind == .link)
        #expect(saved.text == "https://updated.example")
        #expect(saved.captureTime == updatedRegister.captureTime)
        #expect(saved.entryTime == updatedRegister.entryTime)
        #expect(saved.updatedAt == updatedRegister.updatedAt)
        #expect(saved.isSyncEligible)
        #expect(saved.snapshotPayload == nil)
        #expect(try store.historyCapacity() == 100)
        #expect(
            try SyncRemoteFixtures.persistedCapacityUpdatedAt(of: store)
                == base.addingTimeInterval(23)
        )
        #expect(try store.putboards().filter { $0.id == board.id }.count == 1)
        #expect(try store.registers().filter { $0.id == first.id }.count == 1)
    }
}
