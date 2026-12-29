import Foundation
import Testing

@testable import Put

@MainActor
struct HistoryCapacityContractTests {
    @Test func validatorAcceptsOnlySharedAllowedCounts() {
        for count in HistoryCapacity.allowedCounts {
            #expect(HistoryCapacity.isAllowed(count))
            #expect(HistoryCapacity.validated(count) == count)
        }
        for count in [0, 1, 7, 99, 101, 999, 1_001, 100_001, -100] {
            #expect(!HistoryCapacity.isAllowed(count))
            #expect(HistoryCapacity.validated(count) == HistoryCapacity.defaultCount)
        }
    }

    @Test func storeReturnsDefaultForInvalidStoredSettings() throws {
        let store = try StorageFixtures.makeStore()
        #expect(try store.historyCapacity() == HistoryCapacity.defaultCount)

        for raw in ["0", "7", "999", "-1", "", "not-a-number"] {
            try store.setSetting(raw, forKey: HistoryCapacity.settingKey)
            #expect(try store.historyCapacity() == HistoryCapacity.defaultCount)
        }

        try store.setSetting("100", forKey: HistoryCapacity.settingKey)
        #expect(try store.historyCapacity() == 100)
    }

    @Test func setHistoryCapacityRejectsInvalidCountAndKeepsStoredValue() throws {
        let store = try StorageFixtures.makeStore()
        try store.setHistoryCapacity(100)

        #expect(throws: PutStoreError.invalidHistoryCapacity(7)) {
            try store.setHistoryCapacity(7)
        }
        #expect(try store.historyCapacity() == 100)
        #expect(try store.setting(forKey: HistoryCapacity.settingKey) == "100")
    }

    @Test func remoteApplyIgnoresInvalidCapacityAndAcceptsAllowedCapacity() throws {
        let store = try StorageFixtures.makeStore()
        try store.setHistoryCapacity(100)
        let timestamp = StorageFixtures.timestamp

        try store.applyRemoteHistoryCapacity(7, updatedAt: timestamp)
        #expect(try store.historyCapacity() == 100)
        #expect(try store.setting(forKey: HistoryCapacity.settingKey) == "100")

        try store.applyRemote(
            ProjectionSnapshot(
                putboards: [],
                registers: [],
                historyCapacity: 42,
                historyCapacityUpdatedAt: timestamp.addingTimeInterval(60)
            )
        )
        #expect(try store.historyCapacity() == 100)
        #expect(try store.setting(forKey: HistoryCapacity.settingKey) == "100")

        try store.applyRemoteHistoryCapacity(10_000, updatedAt: timestamp)
        #expect(try store.historyCapacity() == 10_000)
        #expect(try store.setting(forKey: HistoryCapacity.settingKey) == "10000")
    }

    @Test func modelInitAndRefreshUseValidatedCapacity() throws {
        let base = try StorageFixtures.makeStore()
        let store = ConfigurablePutStore(base: base)

        store.historyCapacityOverride = 7
        let model = GeneralSettingsFixtures.makeModel(store: store)
        #expect(model.historyCapacity == HistoryCapacity.defaultCount)
        #expect(model.historyCapacityIndex == HistoryCapacity.index(for: HistoryCapacity.defaultCount))

        store.historyCapacityOverride = 10_000
        model.refreshFromStore()
        #expect(model.historyCapacity == 10_000)

        store.historyCapacityOverride = 42
        model.refreshFromStore()
        #expect(model.historyCapacity == HistoryCapacity.defaultCount)
    }
}
