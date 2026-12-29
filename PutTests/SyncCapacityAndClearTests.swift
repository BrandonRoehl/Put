import Foundation
import Testing
@testable import Put

@MainActor
struct SyncCapacityAndClearTests {
    @Test func localCapacityChangeUploadsTrimsAndLeavesCustomPutboardsUntouched() async throws {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: StorageFixtures.timestamp))
        let custom = try store.createPutboard(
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
            onDataChange: { syncModel.refreshNow() }
        )
        general.setHistoryCapacity(100)

        #expect(try store.historyCapacity() == 100)
        let history = try store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.first?.text == "history 104")
        #expect(history.last?.text == "history 5")
        #expect(try store.registers(onPutboard: custom.id).count == 3)
        let projected = try #require(factory.transports[0].uploads.last)
        #expect(projected.historyCapacity == 100)
        #expect(projected.registers.count == 103)
        let projectedHistoryIDs = Set(
            projected.registers
                .filter { $0.putboardID == PutboardIdentifiers.clipboardHistory }
                .map(\.id)
        )
        #expect(projectedHistoryIDs == Set(history.map(\.id)))
        #expect(projected.registers.contains { $0.putboardID == custom.id })
    }

    @Test func remoteCapacityAppliesAndTrimsEvictedEligibleRegistersFromProjection() async throws {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: StorageFixtures.timestamp))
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
        model.refreshNow()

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
        try store.savePutboard(.clipboardHistory(updatedAt: StorageFixtures.timestamp))
        try store.setHistoryCapacity(100)
        let old = SyncTestFixtures.textRegister(
            text: "old",
            at: StorageFixtures.timestamp
        )
        let keep = SyncTestFixtures.textRegister(
            text: "keep",
            at: StorageFixtures.timestamp.addingTimeInterval(1)
        )
        try store.saveRegister(old)
        try store.saveRegister(keep)
        for index in 0..<97 {
            try store.saveRegister(
                SyncTestFixtures.textRegister(
                    text: "filler \(index)",
                    at: StorageFixtures.timestamp.addingTimeInterval(
                        2 + Double(index) * 0.01
                    )
                )
            )
        }
        let localOnly = RegisterSnapshot(
            id: UUID(),
            putboardID: PutboardIdentifiers.clipboardHistory,
            kind: .image,
            localPayload: Data([1, 2, 3]),
            isSyncEligible: false,
            captureTime: StorageFixtures.timestamp.addingTimeInterval(10),
            entryTime: StorageFixtures.timestamp.addingTimeInterval(10),
            updatedAt: StorageFixtures.timestamp.addingTimeInterval(10)
        )
        try store.saveRegister(localOnly)
        let factory = SyncTestTransportFactory()
        let (model, _) = SyncTestFixtures.makeModel(store: store, factory: factory)
        await model.setEnabled(true)
        let transport = try #require(factory.transports.first)
        let uploadedIDs = Set(transport.remoteSnapshot.registers.map(\.id))
        #expect(uploadedIDs.count == 99)
        #expect(uploadedIDs.contains(old.id))
        #expect(uploadedIDs.contains(keep.id))
        #expect(!uploadedIDs.contains(localOnly.id))

        let afterOld = SyncTestFixtures.textRegister(
            text: "after old",
            at: StorageFixtures.timestamp.addingTimeInterval(200)
        )
        try store.saveRegister(afterOld)
        _ = try store.trimClipboardHistory()
        model.refreshNow()

        #expect(try store.register(id: old.id) == nil)
        #expect(try store.register(id: keep.id) != nil)
        #expect(try store.register(id: localOnly.id) != nil)
        #expect(!transport.remoteSnapshot.registers.contains { $0.id == old.id })
        #expect(transport.remoteSnapshot.registers.contains { $0.id == keep.id })
        #expect(!transport.remoteSnapshot.registers.contains { $0.id == localOnly.id })

        let afterKeep = SyncTestFixtures.textRegister(
            text: "after keep",
            at: StorageFixtures.timestamp.addingTimeInterval(201)
        )
        try store.saveRegister(afterKeep)
        _ = try store.trimClipboardHistory()
        model.refreshNow()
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
            onDataChange: { syncModel.refreshNow() }
        )
        #expect(general.clearClipboardHistory() == 2)

        #expect(try store.clipboardHistoryRegisters().isEmpty)
        #expect(try store.putboard(id: StorageFixtures.customBoardID) != nil)
        #expect(try store.register(id: StorageFixtures.customRegisterID) != nil)
        let projected = try #require(transport.uploads.last)
        #expect(!projected.registers.contains { $0.id == StorageFixtures.historyRegisterID })
        #expect(!projected.registers.contains { $0.id == StorageFixtures.localOnlyRegisterID })
        #expect(projected.registers.contains { $0.id == StorageFixtures.customRegisterID })
        #expect(projected.putboards.contains { $0.id == StorageFixtures.customBoardID })
    }
}
