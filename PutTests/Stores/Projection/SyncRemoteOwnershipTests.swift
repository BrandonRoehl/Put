import Foundation
import Testing

@testable import Put

struct SyncRemoteOwnershipTests {
    private let base = SyncRemoteFixtures.base

    @Test func completeSnapshotAppliesRegisterBinsBeforeRegistersOwnedByThem() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let board = SyncRemoteFixtures.board(name: "Fresh Board")
        let register = SyncRemoteFixtures.register(
            owner: board.id,
            text: "owned by fresh board"
        )
        let snapshot = ProjectionSnapshot(
            registerBins: [board],
            registers: [register],
            historyCapacity: 100,
            historyCapacityUpdatedAt: base.addingTimeInterval(10)
        )

        try store.applyRemote(snapshot)

        #expect(try StorageFixtures.persistedRegisterBins(of: store).contains(board))
        let persisted = try #require(try store.register(id: register.id))
        #expect(persisted.registerBinID == board.id)
        #expect(persisted.text == "owned by fresh board")
        #expect(try store.historyCapacity() == 100)
    }

    @Test func individualRemoteRegisterAcceptsHistoryAndCustomOwners() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let custom = try store.createRegisterBin(name: "Custom", color: .blue, at: base)
        let historyRegister = SyncRemoteFixtures.register(
            owner: RegisterBinIdentifiers.clipboardHistory,
            text: "history"
        )
        let customRegister = SyncRemoteFixtures.register(owner: custom.id, text: "custom")

        try store.applyRemoteRegister(historyRegister)
        try store.applyRemoteRegister(customRegister)

        #expect(
            try store.register(id: historyRegister.id)?.registerBinID
                == RegisterBinIdentifiers.clipboardHistory)
        #expect(try store.register(id: customRegister.id)?.registerBinID == custom.id)
        let persisted = try StorageFixtures.persistedRegisters(of: store)
        #expect(persisted.contains { $0.id == historyRegister.id })
        #expect(persisted.contains { $0.id == customRegister.id })
    }

    @Test func individualRemoteRegisterNormalizesNilOwnerOnlyWhenHistoryExists() throws {
        let store = try StorageFixtures.makeStore()
        let withoutHistory = SyncRemoteFixtures.register(owner: nil, text: "orphan")

        #expect(throws: PutStoreError.registerBinNotFound(RegisterBinIdentifiers.clipboardHistory)) {
            try store.applyRemoteRegister(withoutHistory)
        }
        #expect(try StorageFixtures.persistedRegisters(of: store).isEmpty)

        let custom = try store.createRegisterBin(name: "Only custom", color: .green, at: base)
        let stillMissing = SyncRemoteFixtures.register(owner: nil, text: "still")
        #expect(throws: PutStoreError.registerBinNotFound(RegisterBinIdentifiers.clipboardHistory)) {
            try store.applyRemoteRegister(stillMissing)
        }
        #expect(try store.registerBin(id: custom.id) != nil)
        #expect(try store.register(id: stillMissing.id) == nil)
        #expect(try StorageFixtures.persistedRegisters(of: store).isEmpty)

        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let normalized = SyncRemoteFixtures.register(owner: nil, text: "normalized")
        try store.applyRemoteRegister(normalized)

        let saved = try #require(try store.register(id: normalized.id))
        #expect(saved.registerBinID == RegisterBinIdentifiers.clipboardHistory)
        #expect(
            try StorageFixtures.persistedRegisters(of: store).first?.registerBinID
                == RegisterBinIdentifiers.clipboardHistory
        )
    }

    @Test func individualRemoteRegisterRejectsUnknownOwnerWithoutChangingState() throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let registersBefore = try StorageFixtures.persistedRegisters(of: store)
        let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
        let unknown = UUID()
        let incoming = SyncRemoteFixtures.register(owner: unknown, text: "unknown owner")

        #expect(throws: PutStoreError.registerBinNotFound(unknown)) {
            try store.applyRemoteRegister(incoming)
        }

        #expect(try StorageFixtures.persistedRegisters(of: store) == registersBefore)
        #expect(try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore)
        #expect(try store.register(id: incoming.id) == nil)
    }

    @Test func completeSnapshotWithUnknownOwnerRollsBackEveryStagedChange() throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
        let registersBefore = try StorageFixtures.persistedRegisters(of: store)
        let capacityBefore = try store.historyCapacity()
        let capacityUpdatedAtBefore = try SyncRemoteFixtures.persistedCapacityUpdatedAt(
            of: store
        )
        var renamedBoard = try #require(
            try store.registerBin(id: StorageFixtures.customBoardID)
        )
        renamedBoard.name = "Staged Rename"
        renamedBoard.orderIndex = 9
        renamedBoard.updatedAt = base.addingTimeInterval(15)
        var updatedExisting = ProjectedRegisterSnapshot(
            canonical: try #require(
                try store.register(id: StorageFixtures.historyRegisterID)
            )
        )
        updatedExisting.text = "staged update"
        updatedExisting.updatedAt = base.addingTimeInterval(16)
        let newBoard = SyncRemoteFixtures.board(name: "Staged Board")
        let validRegister = SyncRemoteFixtures.register(
            owner: newBoard.id,
            text: "staged register"
        )
        let unknown = UUID()
        let invalidRegister = SyncRemoteFixtures.register(owner: unknown, text: "invalid")
        let snapshot = ProjectionSnapshot(
            registerBins: [renamedBoard, newBoard],
            registers: [updatedExisting, validRegister, invalidRegister],
            historyCapacity: 100,
            historyCapacityUpdatedAt: base.addingTimeInterval(20)
        )

        #expect(throws: PutStoreError.registerBinNotFound(unknown)) {
            try store.applyRemote(snapshot)
        }

        #expect(try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore)
        #expect(try StorageFixtures.persistedRegisters(of: store) == registersBefore)
        #expect(try store.registerBin(id: newBoard.id) == nil)
        #expect(try store.register(id: validRegister.id) == nil)
        #expect(try store.register(id: invalidRegister.id) == nil)
        #expect(try store.historyCapacity() == capacityBefore)
        #expect(
            try SyncRemoteFixtures.persistedCapacityUpdatedAt(of: store)
                == capacityUpdatedAtBefore
        )
    }

    @Test func remoteApplicationNeverPromotesOrOverwritesLocalOnlyRegisters() throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let localBefore = try #require(
            try store.register(id: StorageFixtures.localOnlyRegisterID)
        )
        let collision = ProjectedRegisterSnapshot(
            id: StorageFixtures.localOnlyRegisterID,
            registerBinID: StorageFixtures.customBoardID,
            kind: .text,
            text: "remote collision",
            captureTime: base.addingTimeInterval(100),
            entryTime: base.addingTimeInterval(100),
            updatedAt: base.addingTimeInterval(100)
        )

        try store.applyRemoteRegister(collision)
        let snapshot = ProjectionSnapshot(
            registerBins: [],
            registers: [collision],
            historyCapacity: 100,
            historyCapacityUpdatedAt: base.addingTimeInterval(101)
        )
        try store.applyRemote(snapshot)

        let localAfter = try #require(
            try store.register(id: StorageFixtures.localOnlyRegisterID)
        )
        #expect(localAfter == localBefore)
        #expect(!localAfter.isSyncEligible)
        #expect(localAfter.localPayload == Data([0x89, 0x50, 0x4E, 0x47]))
        #expect(
            try store.projectionSnapshot().registers.allSatisfy {
                $0.id != StorageFixtures.localOnlyRegisterID
            }
        )
    }
}
