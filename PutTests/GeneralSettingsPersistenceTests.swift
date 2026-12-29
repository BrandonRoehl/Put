import Foundation
import Testing

@testable import Put

@MainActor
struct GeneralSettingsPersistenceTests {
    @Test func failedSettingWritesDoNotPublishStateOrFireCallbacks() throws {
        let base = try StorageFixtures.makeStore()
        let store = ConfigurablePutStore(base: base)
        store.failingSettingKeys = [
            GeneralSettingKeys.alwaysPastePlainText,
            GeneralSettingKeys.soundEffectsEnabled,
            GeneralSettingKeys.showMenuBarIcon,
            FileStorageMode.settingKey,
        ]
        var plainTextCallbacks: [Bool] = []
        var menuBarCallbacks: [Bool] = []
        var dataCallbacks = 0
        let model = GeneralSettingsFixtures.makeModel(
            store: store,
            onAlwaysPastePlainTextChange: { plainTextCallbacks.append($0) },
            onMenuBarVisibilityChange: { menuBarCallbacks.append($0) },
            onDataChange: { dataCallbacks += 1 }
        )

        #expect(!model.alwaysPastePlainText)
        #expect(model.fileStorageMode == .reference)
        #expect(!model.soundEffectsEnabled)
        #expect(model.showMenuBarIcon)

        model.setAlwaysPastePlainText(true)
        model.setFileStorageMode(.storeCopies)
        model.setSoundEffectsEnabled(true)
        model.setShowMenuBarIcon(false)

        #expect(!model.alwaysPastePlainText)
        #expect(model.fileStorageMode == .reference)
        #expect(!model.soundEffectsEnabled)
        #expect(model.showMenuBarIcon)
        #expect(try !base.alwaysPastePlainText())
        #expect(try base.fileStorageMode() == .reference)
        #expect(try !base.soundEffectsEnabled())
        #expect(try base.showMenuBarIcon())
        #expect(plainTextCallbacks.isEmpty)
        #expect(menuBarCallbacks.isEmpty)
        #expect(dataCallbacks == 0)
    }

    @Test func failedCapacityAndClearWritesDoNotPublishOrNotify() throws {
        let base = try StorageFixtures.makeStore()
        let store = ConfigurablePutStore(base: base)
        var dataCallbacks = 0
        let model = GeneralSettingsFixtures.makeModel(
            store: store,
            onDataChange: { dataCallbacks += 1 }
        )

        store.failHistoryCapacity = true
        model.setHistoryCapacity(100)
        #expect(model.historyCapacity == HistoryCapacity.defaultCount)
        #expect(try base.historyCapacity() == HistoryCapacity.defaultCount)
        #expect(dataCallbacks == 0)

        store.failHistoryCapacity = false
        store.failTrim = true
        model.setHistoryCapacity(100)
        #expect(model.historyCapacity == 100)
        #expect(try base.historyCapacity() == 100)
        #expect(dataCallbacks == 1)

        store.failTrim = false
        store.failClear = true
        #expect(model.clearClipboardHistory() == 0)
        #expect(dataCallbacks == 1)
    }

    @Test func launchAtLoginStoreFailureStillReflectsActualServiceStatus() throws {
        let base = try StorageFixtures.makeStore()
        try base.setLaunchAtLogin(false)
        let store = ConfigurablePutStore(base: base)
        let service = FakeLaunchAtLoginService(isEnabled: false)
        let model = GeneralSettingsFixtures.makeModel(store: store, launch: service)
        #expect(!model.launchAtLoginEnabled)

        store.failingSettingKeys = [GeneralSettingKeys.launchAtLogin]
        model.setLaunchAtLoginEnabled(true)

        #expect(service.isEnabled)
        #expect(model.launchAtLoginEnabled)
        #expect(try !base.launchAtLogin())
    }
}
