import Foundation
import Testing

@testable import Put

private enum CapacitySaveError: Error, Equatable {
    case failed
}

struct HistoryCapacityAtomicityTests {
    private let base = StorageFixtures.timestamp
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func register(
        text: String,
        on boardID: UUID,
        at date: Date
    ) -> RegisterSnapshot {
        RegisterSnapshot(
            id: UUID(),
            registerBinID: boardID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
    }

    private func makeStore(
        historyCount: Int,
        customCount: Int = 3
    ) throws -> (store: SwiftDataPutStore, customID: UUID) {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let custom = try store.createRegisterBin(name: "Keep", color: .green, at: base)
        for index in 0..<historyCount {
            try store.saveRegister(
                register(
                    text: "history \(index)",
                    on: historyID,
                    at: base.addingTimeInterval(Double(index))
                )
            )
        }
        for index in 0..<customCount {
            try store.saveRegister(
                register(
                    text: "custom \(index)",
                    on: custom.id,
                    at: base.addingTimeInterval(Double(index))
                )
            )
        }
        return (store, custom.id)
    }

    @Test func loweringCapacityEvictsOldestEntrantsAndPreservesOrderAndCustoms() throws {
        let (store, customID) = try makeStore(historyCount: 105)
        let customBefore = try store.registers(onRegisterBin: customID)
        let allBefore = try store.registers()
        let expectedEvictedIDs = Set(
            allBefore
                .filter { $0.registerBinID == historyID }
                .sorted { ($0.entryTime ?? .distantPast) > ($1.entryTime ?? .distantPast) }
                .suffix(5)
                .map(\.id)
        )

        try store.setHistoryCapacity(100)

        #expect(try store.historyCapacity() == 100)
        #expect(
            try StorageFixtures.persistedSetting(
                forKey: HistoryCapacity.settingKey,
                of: store
            ) == "100"
        )
        let history = try store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.first?.text == "history 104")
        #expect(history.last?.text == "history 5")
        #expect(
            history.map(\.text) == (5..<105).reversed().map { "history \($0)" }
        )
        #expect(Set(history.map(\.id)).isDisjoint(with: expectedEvictedIDs))
        for id in expectedEvictedIDs {
            #expect(try store.register(id: id) == nil)
        }
        let persisted = try StorageFixtures.persistedRegisters(of: store)
        #expect(persisted == (try store.registers()))
        #expect(try store.registers(onRegisterBin: customID) == customBefore)
        #expect(try store.registers(onRegisterBin: customID).count == 3)
    }

    @Test func equalEntryTimesEvictHighestIdentityAndKeepRegisterBinOrder() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let ids = (0..<105).map { index in
            UUID(
                uuidString: String(
                    format: "30000000-0000-0000-0000-%012d",
                    index
                )
            )!
        }
        for (index, id) in ids.enumerated() {
            try store.saveRegister(
                RegisterSnapshot(
                    id: id,
                    registerBinID: historyID,
                    kind: .text,
                    text: "equal \(index)",
                    isSyncEligible: true,
                    captureTime: base,
                    entryTime: base,
                    updatedAt: base
                )
            )
        }

        try store.setHistoryCapacity(100)

        #expect(try store.clipboardHistoryRegisters().map(\.id) == Array(ids.prefix(100)))
        for id in ids.suffix(5) {
            #expect(try store.register(id: id) == nil)
        }
    }

    @Test func raisingCapacityOnlyUpdatesStoredLimitAndLeavesRegistersAndBoardsUnchanged() throws {
        let (store, customID) = try makeStore(historyCount: 5, customCount: 2)
        try store.setHistoryCapacity(100)
        let registersBefore = try StorageFixtures.persistedRegisters(of: store)
        let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)

        try store.setHistoryCapacity(1_000)

        #expect(try store.historyCapacity() == 1_000)
        #expect(
            try StorageFixtures.persistedSetting(
                forKey: HistoryCapacity.settingKey,
                of: store
            ) == "1000"
        )
        #expect(try StorageFixtures.persistedRegisters(of: store) == registersBefore)
        #expect(try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore)
        #expect(try store.registers(onRegisterBin: customID).count == 2)
    }

    @Test func invalidCapacityLeavesPreviousCapacityAndAllStateUnchanged() throws {
        let (store, _) = try makeStore(historyCount: 105)
        try store.setHistoryCapacity(100)
        let registersBefore = try StorageFixtures.persistedRegisters(of: store)
        let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
        let settingBefore = try StorageFixtures.persistedSetting(
            forKey: HistoryCapacity.settingKey,
            of: store
        )

        #expect(throws: PutStoreError.invalidHistoryCapacity(250)) {
            try store.setHistoryCapacity(250)
        }

        #expect(try store.historyCapacity() == 100)
        #expect(
            try StorageFixtures.persistedSetting(
                forKey: HistoryCapacity.settingKey,
                of: store
            ) == settingBefore
        )
        #expect(try StorageFixtures.persistedRegisters(of: store) == registersBefore)
        #expect(try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore)
        #expect(try store.registers() == registersBefore)
    }

    @Test func failedLoweringRollsBackSettingAndStagedEvictions() throws {
        let (store, customID) = try makeStore(historyCount: 105)
        let registersBefore = try StorageFixtures.persistedRegisters(of: store)
        let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
        let settingBefore = try StorageFixtures.persistedSetting(
            forKey: HistoryCapacity.settingKey,
            of: store
        )
        #expect(try store.historyCapacity() == 1_000)
        store.injectedSaveFailure = CapacitySaveError.failed

        #expect(throws: CapacitySaveError.failed) {
            try store.setHistoryCapacity(100)
        }

        #expect(store.injectedSaveFailure == nil)
        #expect(try store.historyCapacity() == 1_000)
        #expect(
            try StorageFixtures.persistedSetting(
                forKey: HistoryCapacity.settingKey,
                of: store
            ) == settingBefore
        )
        #expect(try StorageFixtures.persistedRegisters(of: store) == registersBefore)
        #expect(try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore)
        #expect(try store.registers() == registersBefore)
        let history = try store.clipboardHistoryRegisters()
        #expect(history.count == 105)
        #expect(history.first?.text == "history 104")
        #expect(history.last?.text == "history 0")
        #expect(try store.registers(onRegisterBin: customID).count == 3)
    }

    @Test func failedRaisingRollsBackStagedCapacitySetting() throws {
        let (store, _) = try makeStore(historyCount: 5, customCount: 2)
        try store.setHistoryCapacity(100)
        let registersBefore = try StorageFixtures.persistedRegisters(of: store)
        store.injectedSaveFailure = CapacitySaveError.failed

        #expect(throws: CapacitySaveError.failed) {
            try store.setHistoryCapacity(1_000)
        }

        #expect(try store.historyCapacity() == 100)
        #expect(
            try StorageFixtures.persistedSetting(
                forKey: HistoryCapacity.settingKey,
                of: store
            ) == "100"
        )
        #expect(try StorageFixtures.persistedRegisters(of: store) == registersBefore)
    }

    @Test func evictionFetchesOnlyHistoryOverflowInBoundedQuery() throws {
        let (store, _) = try makeStore(historyCount: 105)
        var limits: [Int?] = []
        var resultCounts: [Int] = []
        store.registerFetchObserver = { descriptor, resultCount in
            limits.append(descriptor.fetchLimit)
            resultCounts.append(resultCount)
        }

        try store.setHistoryCapacity(100)

        #expect(limits == [5])
        #expect(resultCounts == [5])
    }

    @Test func explicitTrimAndLocalAdmissionKeepSingleEvictionOrder() throws {
        let (store, customID) = try makeStore(historyCount: 105)
        try store.setHistoryCapacity(100)
        let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)

        #expect(try store.trimClipboardHistory(at: base).isEmpty)
        #expect(try store.clipboardHistoryRegisters().count == 100)

        let newest = register(
            text: "newest",
            on: historyID,
            at: base.addingTimeInterval(500)
        )
        try store.saveRegister(newest)

        let history = try store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.first?.id == newest.id)
        #expect(history.last?.text == "history 6")
        #expect(try store.registers(onRegisterBin: customID).count == 3)
        #expect(try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore)
        #expect(try StorageFixtures.persistedRegisters(of: store) == (try store.registers()))
    }
}
