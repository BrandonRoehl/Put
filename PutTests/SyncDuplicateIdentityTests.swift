import Foundation
import SwiftData
import Testing
@testable import Put

@MainActor
struct SyncDuplicateIdentityTests {
    @Test func duplicateRemoteRegisterIDsApplyNewestDeterministically() throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let earlier = StorageFixtures.timestamp.addingTimeInterval(10)
        let later = StorageFixtures.timestamp.addingTimeInterval(20)
        let olderFirstID = UUID()
        let newerFirstID = UUID()
        var remote = try store.projectionSnapshot()
        remote.registers.append(contentsOf: [
            makeRegister(id: olderFirstID, text: "older", updatedAt: earlier),
            makeRegister(id: olderFirstID, text: "newer", updatedAt: later),
            makeRegister(id: newerFirstID, text: "newer", updatedAt: later),
            makeRegister(id: newerFirstID, text: "older", updatedAt: earlier),
        ])
        let transport = SyncTestTransport(remoteSnapshot: remote)

        try SyncProjectionReconciler(store: store, transport: transport).sync()

        #expect(try store.register(id: olderFirstID)?.text == "newer")
        #expect(try store.register(id: newerFirstID)?.text == "newer")
        let uploaded = try #require(transport.uploads.last)
        let olderFirstRows = uploaded.registers.filter { $0.id == olderFirstID }
        let newerFirstRows = uploaded.registers.filter { $0.id == newerFirstID }
        #expect(olderFirstRows.count == 1)
        #expect(newerFirstRows.count == 1)
        #expect(olderFirstRows.first?.text == "newer")
        #expect(newerFirstRows.first?.text == "newer")
    }

    @Test func duplicateRemotePutboardIDsApplyNewestDeterministically() throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let earlier = StorageFixtures.timestamp.addingTimeInterval(10)
        let later = StorageFixtures.timestamp.addingTimeInterval(20)
        let olderFirstID = UUID()
        let newerFirstID = UUID()
        var remote = try store.projectionSnapshot()
        remote.putboards.append(contentsOf: [
            makeBoard(id: olderFirstID, name: "Older", updatedAt: earlier),
            makeBoard(id: olderFirstID, name: "Newer", updatedAt: later),
            makeBoard(id: newerFirstID, name: "Newer", updatedAt: later),
            makeBoard(id: newerFirstID, name: "Older", updatedAt: earlier),
        ])
        let transport = SyncTestTransport(remoteSnapshot: remote)

        try SyncProjectionReconciler(store: store, transport: transport).sync()

        #expect(try store.putboard(id: olderFirstID)?.name == "Newer")
        #expect(try store.putboard(id: newerFirstID)?.name == "Newer")
        let uploaded = try #require(transport.uploads.last)
        let olderFirstRows = uploaded.putboards.filter { $0.id == olderFirstID }
        let newerFirstRows = uploaded.putboards.filter { $0.id == newerFirstID }
        #expect(olderFirstRows.count == 1)
        #expect(newerFirstRows.count == 1)
        #expect(olderFirstRows.first?.name == "Newer")
        #expect(newerFirstRows.first?.name == "Newer")
    }

    @Test func nilUpdatedAtLosesToDatedRemoteRows() throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let dated = StorageFixtures.timestamp.addingTimeInterval(30)
        let nilFirstRegisterID = UUID()
        let datedFirstRegisterID = UUID()
        let nilFirstBoardID = UUID()
        let datedFirstBoardID = UUID()
        var remote = try store.projectionSnapshot()
        remote.registers.append(contentsOf: [
            makeRegister(id: nilFirstRegisterID, text: "undated", updatedAt: nil),
            makeRegister(id: nilFirstRegisterID, text: "dated", updatedAt: dated),
            makeRegister(id: datedFirstRegisterID, text: "dated", updatedAt: dated),
            makeRegister(id: datedFirstRegisterID, text: "undated", updatedAt: nil),
        ])
        remote.putboards.append(contentsOf: [
            makeBoard(id: nilFirstBoardID, name: "Undated", updatedAt: nil),
            makeBoard(id: nilFirstBoardID, name: "Dated", updatedAt: dated),
            makeBoard(id: datedFirstBoardID, name: "Dated", updatedAt: dated),
            makeBoard(id: datedFirstBoardID, name: "Undated", updatedAt: nil),
        ])
        let transport = SyncTestTransport(remoteSnapshot: remote)

        try SyncProjectionReconciler(store: store, transport: transport).sync()

        #expect(try store.register(id: nilFirstRegisterID)?.text == "dated")
        #expect(try store.register(id: datedFirstRegisterID)?.text == "dated")
        #expect(try store.putboard(id: nilFirstBoardID)?.name == "Dated")
        #expect(try store.putboard(id: datedFirstBoardID)?.name == "Dated")
        let uploaded = try #require(transport.uploads.last)
        #expect(uploaded.registers.filter { $0.id == nilFirstRegisterID }.count == 1)
        #expect(uploaded.registers.filter { $0.id == datedFirstRegisterID }.count == 1)
        #expect(uploaded.putboards.filter { $0.id == nilFirstBoardID }.count == 1)
        #expect(uploaded.putboards.filter { $0.id == datedFirstBoardID }.count == 1)
    }

    @Test func applyRemoteDeduplicatesDuplicateRowsNewestWins() throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let earlier = StorageFixtures.timestamp.addingTimeInterval(10)
        let later = StorageFixtures.timestamp.addingTimeInterval(20)
        let boardID = UUID()
        let registerID = UUID()
        let snapshot = ProjectionSnapshot(
            putboards: [
                makeBoard(id: boardID, name: "Newer", updatedAt: later),
                makeBoard(id: boardID, name: "Older", updatedAt: earlier),
            ],
            registers: [
                makeRegister(id: registerID, text: "newer", updatedAt: later),
                makeRegister(id: registerID, text: "older", updatedAt: earlier),
            ],
            historyCapacity: HistoryCapacity.defaultCount,
            historyCapacityUpdatedAt: StorageFixtures.timestamp
        )

        try store.applyRemote(snapshot)

        #expect(try store.register(id: registerID)?.text == "newer")
        #expect(try store.putboard(id: boardID)?.name == "Newer")
    }

    @Test func currentSnapshotCollapsesDuplicateProjectionRows() throws {
        let container = try ModelContainer(
            for: ProjectionSchema.schema,
            configurations: [
                PutStoreConfiguration.projection(inMemory: true, cloudKitEnabled: false)
            ]
        )
        let earlier = StorageFixtures.timestamp.addingTimeInterval(10)
        let later = StorageFixtures.timestamp.addingTimeInterval(20)
        let boardID = UUID()
        let registerID = UUID()
        let context = ModelContext(container)
        context.insert(
            ProjectedPutboard(id: boardID, name: "Older", updatedAt: earlier)
        )
        context.insert(
            ProjectedPutboard(id: boardID, name: "Newer", updatedAt: later)
        )
        context.insert(
            ProjectedPutboard(id: boardID, name: "Undated", updatedAt: nil)
        )
        context.insert(
            ProjectedRegister(
                id: registerID,
                putboardID: PutboardIdentifiers.clipboardHistory,
                kindRawValue: RegisterKind.text.rawValue,
                text: "older",
                captureTime: earlier,
                entryTime: earlier,
                updatedAt: earlier
            )
        )
        context.insert(
            ProjectedRegister(
                id: registerID,
                putboardID: PutboardIdentifiers.clipboardHistory,
                kindRawValue: RegisterKind.text.rawValue,
                text: "newer",
                captureTime: later,
                entryTime: later,
                updatedAt: later
            )
        )
        context.insert(
            ProjectedRegister(
                id: registerID,
                putboardID: PutboardIdentifiers.clipboardHistory,
                kindRawValue: RegisterKind.text.rawValue,
                text: "undated",
                updatedAt: nil
            )
        )
        try context.save()
        let transport = SwiftDataProjectionTransport(container: container)

        let snapshot = try transport.currentSnapshot()

        let boards = snapshot.putboards.filter { $0.id == boardID }
        #expect(boards.count == 1)
        #expect(boards.first?.name == "Newer")
        let registers = snapshot.registers.filter { $0.id == registerID }
        #expect(registers.count == 1)
        #expect(registers.first?.text == "newer")
    }
}

private extension SyncDuplicateIdentityTests {
    func makeRegister(
        id: UUID,
        text: String,
        updatedAt: Date?
    ) -> ProjectedRegisterSnapshot {
        ProjectedRegisterSnapshot(
            id: id,
            putboardID: PutboardIdentifiers.clipboardHistory,
            kind: .text,
            text: text,
            captureTime: updatedAt,
            entryTime: updatedAt,
            updatedAt: updatedAt
        )
    }

    func makeBoard(
        id: UUID,
        name: String,
        updatedAt: Date?
    ) -> PutboardSnapshot {
        PutboardSnapshot(
            id: id,
            name: name,
            orderIndex: 1,
            updatedAt: updatedAt
        )
    }
}
