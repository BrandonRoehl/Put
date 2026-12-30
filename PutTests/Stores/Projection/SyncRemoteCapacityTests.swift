import Foundation
import Testing

@testable import Put

struct SyncRemoteCapacityTests {
    private let base = SyncRemoteFixtures.base

    private func customRegisterID(_ index: Int) -> UUID {
        UUID(uuidString: String(format: "30000000-0000-0000-0000-%012d", index))!
    }

    private func customRegister(
        _ index: Int,
        on boardID: UUID
    ) -> RegisterSnapshot {
        var register = SyncRemoteFixtures.historyRegister(
            id: customRegisterID(index),
            text: "custom \(index)",
            at: base.addingTimeInterval(Double(index))
        )
        register.registerBinID = boardID
        return register
    }

    @Test func individualRemoteCapacityPreservesTimestampAndEvictsAtomically() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let custom = try store.createRegisterBin(name: "Keep", color: .green, at: base)
        try SyncRemoteFixtures.seedHistory(store, count: 105)
        for index in 0..<3 {
            try store.saveRegister(customRegister(index, on: custom.id))
        }
        try store.setSetting("true", forKey: "launchAtLogin")
        let remoteDate = base.addingTimeInterval(500)

        try store.applyRemoteHistoryCapacity(100, updatedAt: remoteDate)

        #expect(try store.historyCapacity() == 100)
        #expect(
            try StorageFixtures.persistedSetting(
                forKey: HistoryCapacity.settingKey,
                of: store
            ) == "100"
        )
        #expect(try SyncRemoteFixtures.persistedCapacityUpdatedAt(of: store) == remoteDate)
        let history = try store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.first?.text == "history 104")
        #expect(history.last?.text == "history 5")
        #expect(try store.registers(onRegisterBin: custom.id).count == 3)
        #expect(
            try StorageFixtures.persistedSetting(
                forKey: "launchAtLogin",
                of: store
            ) == "true"
        )
    }

    @Test func completeSnapshotAppliesCapacityAndEvictionWithBoardsAndRegisters() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let custom = try store.createRegisterBin(name: "Unlimited", color: .purple, at: base)
        try SyncRemoteFixtures.seedHistory(store, count: 105)
        for index in 0..<10 {
            try store.saveRegister(customRegister(index, on: custom.id))
        }
        let newBoard = SyncRemoteFixtures.board(name: "Remote Bin")
        let newRegister = SyncRemoteFixtures.register(
            owner: newBoard.id,
            text: "remote owned",
            at: base.addingTimeInterval(200)
        )
        let snapshot = ProjectionSnapshot(
            registerBins: [newBoard],
            registers: [newRegister],
            historyCapacity: 100,
            historyCapacityUpdatedAt: base.addingTimeInterval(201)
        )

        try store.applyRemote(snapshot)

        #expect(try store.registerBin(id: newBoard.id) == newBoard)
        #expect(try store.register(id: newRegister.id)?.registerBinID == newBoard.id)
        #expect(try store.historyCapacity() == 100)
        #expect(try store.clipboardHistoryRegisters().count == 100)
        #expect(try store.register(id: newRegister.id) != nil)
        #expect(try store.registers(onRegisterBin: custom.id).count == 10)
    }

    @Test func remoteCapacityEvictionLeavesCustomBoardsUnlimited() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let custom = try store.createRegisterBin(name: "Unlimited", color: .purple, at: base)
        let localOnlyID = UUID()
        let oldest = base.addingTimeInterval(-1)
        try store.saveRegister(
            RegisterSnapshot(
                id: localOnlyID,
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .image,
                localPayload: Data([1, 2, 3]),
                isSyncEligible: false,
                captureTime: oldest,
                entryTime: oldest,
                updatedAt: oldest
            )
        )
        try SyncRemoteFixtures.seedHistory(store, count: 100)
        for index in 0..<10 {
            try store.saveRegister(customRegister(index, on: custom.id))
        }
        let snapshot = ProjectionSnapshot(
            registerBins: [],
            registers: [],
            historyCapacity: 100,
            historyCapacityUpdatedAt: base.addingTimeInterval(200)
        )

        try store.applyRemote(snapshot)

        #expect(try store.register(id: localOnlyID) == nil)
        #expect(try store.clipboardHistoryRegisters().count == 100)
        #expect(try store.registers(onRegisterBin: custom.id).count == 10)
        #expect(
            try store.projectionSnapshot().registers.allSatisfy { $0.id != localOnlyID }
        )
    }
}
