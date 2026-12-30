import Foundation
import Testing
@testable import Put

struct SyncCapacityAndClearTests {
    @Test func localCapacityChangeUploadsTrimsAndLeavesCustomRegisterBinsUntouched() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: StorageFixtures.timestamp))
        let custom = try store.createRegisterBin(
            name: "Keep",
            color: .green,
            at: StorageFixtures.timestamp
        )
        for index in 0..<105 {
            try store.saveRegister(
                SyncTestFixtures.textRegister(
                    text: "history \(index)",
                    at: StorageFixtures.timestamp.addingTimeInterval(Double(index))
                )
            )
        }
        for index in 0..<3 {
            try store.saveRegister(
                SyncTestFixtures.textRegister(
                    on: custom.id,
                    text: "custom \(index)",
                    at: StorageFixtures.timestamp.addingTimeInterval(Double(index))
                )
            )
        }
        let factory = SyncTestTransportFactory()
        let (syncModel, _) = SyncTestFixtures.makeModel(store: store, factory: factory)
        await syncModel.setEnabled(true)
        #expect(try store.clipboardHistoryRegisters().count == 105)

        let general = GeneralSettingsFixtures.makeModel(
            store: store,
            onDataChange: { syncModel.requestRefresh() }
        )
        general.setHistoryCapacity(100)
        await syncModel.waitForRefresh()

        #expect(try store.historyCapacity() == 100)
        let history = try store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.first?.text == "history 104")
        #expect(history.last?.text == "history 5")
        #expect(try store.registers(onRegisterBin: custom.id).count == 3)
        let projected = try #require(factory.transports[0].uploads.last)
        #expect(projected.historyCapacity == 100)
        #expect(projected.registers.count == 103)
        let projectedHistoryIDs = Set(
            projected.registers
                .filter { $0.registerBinID == RegisterBinIdentifiers.clipboardHistory }
                .map(\.id)
        )
        #expect(projectedHistoryIDs == Set(history.map(\.id)))
        #expect(projected.registers.contains { $0.registerBinID == custom.id })
    }

    @Test func remoteCapacityAppliesAndTrimsEvictedEligibleRegistersFromProjection() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: StorageFixtures.timestamp))
        var registerIDs: [UUID] = []
        for index in 0..<105 {
            let register = SyncTestFixtures.textRegister(
                text: "history \(index)",
                at: StorageFixtures.timestamp.addingTimeInterval(Double(index))
            )
            registerIDs.append(register.id)
            try store.saveRegister(register)
        }
        let factory = SyncTestTransportFactory()
        let (model, _) = SyncTestFixtures.makeModel(store: store, factory: factory)
        await model.setEnabled(true)
        let transport = try #require(factory.transports.first)

        var remote = transport.remoteSnapshot
        remote.historyCapacity = 100
        remote.historyCapacityUpdatedAt = Date().addingTimeInterval(3_600)
        transport.remoteSnapshot = remote
        await model.refresh()

        let history = try store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(try store.historyCapacity() == 100)
        let projected = try #require(transport.uploads.last)
        #expect(projected.historyCapacity == 100)
        #expect(projected.registers.count == 100)
        let evictedIDs = Set(registerIDs.prefix(5))
        #expect(projected.registers.allSatisfy { !evictedIDs.contains($0.id) })
        #expect(Set(history.map(\.id)) == Set(projected.registers.map(\.id)))
    }

    @Test func evictionPropagatesSyncEligibleAndKeepsLocalOnlyOutOfProjection() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: StorageFixtures.timestamp))
        try store.setSetting("3", forKey: HistoryCapacity.settingKey)
        let old = SyncTestFixtures.textRegister(
            text: "old",
            at: StorageFixtures.timestamp
        )
        let keep = SyncTestFixtures.textRegister(
            text: "keep",
            at: StorageFixtures.timestamp.addingTimeInterval(1)
        )
        let localOnly = RegisterSnapshot(
            id: UUID(),
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .image,
            localPayload: Data([1, 2, 3]),
            isSyncEligible: false,
            captureTime: StorageFixtures.timestamp.addingTimeInterval(2),
            entryTime: StorageFixtures.timestamp.addingTimeInterval(2),
            updatedAt: StorageFixtures.timestamp.addingTimeInterval(2)
        )
        try store.saveRegister(old)
        try store.saveRegister(keep)
        try store.saveRegister(localOnly)
        let factory = SyncTestTransportFactory()
        let (model, _) = SyncTestFixtures.makeModel(store: store, factory: factory)
        await model.setEnabled(true)
        let transport = try #require(factory.transports.first)
        let uploadedIDs = Set(transport.remoteSnapshot.registers.map(\.id))
        #expect(uploadedIDs == [old.id, keep.id])

        try store.setSetting("2", forKey: HistoryCapacity.settingKey)
        _ = try store.trimClipboardHistory()
        await model.refresh()

        #expect(try store.register(id: old.id) == nil)
        #expect(try store.register(id: keep.id) != nil)
        #expect(try store.register(id: localOnly.id) != nil)
        #expect(!transport.remoteSnapshot.registers.contains { $0.id == old.id })
        #expect(transport.remoteSnapshot.registers.contains { $0.id == keep.id })
        #expect(!transport.remoteSnapshot.registers.contains { $0.id == localOnly.id })

        try store.setSetting("1", forKey: HistoryCapacity.settingKey)
        _ = try store.trimClipboardHistory()
        await model.refresh()
        #expect(try store.register(id: localOnly.id) != nil)
        #expect(try store.register(id: keep.id) == nil)
        #expect(!transport.remoteSnapshot.registers.contains { $0.id == keep.id })
        #expect(!transport.remoteSnapshot.registers.contains { $0.id == localOnly.id })
    }

    @Test func clearHistoryDeletesOnlyHistoryPropagatesEligibleAndLeavesCustoms() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let factory = SyncTestTransportFactory()
        let (syncModel, _) = SyncTestFixtures.makeModel(store: store, factory: factory)
        await syncModel.setEnabled(true)
        let transport = try #require(factory.transports.first)
        #expect(
            transport.remoteSnapshot.registers.contains {
                $0.id == StorageFixtures.historyRegisterID
            })
        #expect(
            !transport.remoteSnapshot.registers.contains {
                $0.id == StorageFixtures.localOnlyRegisterID
            })

        let general = GeneralSettingsFixtures.makeModel(
            store: store,
            onDataChange: { syncModel.requestRefresh() }
        )
        #expect(general.clearClipboardHistory() == 2)
        await syncModel.waitForRefresh()

        #expect(try store.clipboardHistoryRegisters().isEmpty)
        #expect(try store.registerBin(id: StorageFixtures.customBoardID) != nil)
        #expect(try store.register(id: StorageFixtures.customRegisterID) != nil)
        let projected = try #require(transport.uploads.last)
        #expect(!projected.registers.contains { $0.id == StorageFixtures.historyRegisterID })
        #expect(!projected.registers.contains { $0.id == StorageFixtures.localOnlyRegisterID })
        #expect(projected.registers.contains { $0.id == StorageFixtures.customRegisterID })
        #expect(projected.registerBins.contains { $0.id == StorageFixtures.customBoardID })
    }
}
