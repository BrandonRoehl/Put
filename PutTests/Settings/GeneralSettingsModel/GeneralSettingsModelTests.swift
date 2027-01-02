import AppKit
import Foundation
import Testing

@testable import Put

struct GeneralSettingsModelTests {
	@Test func defaultsPersistDeviceLocallyAndOnlyHistoryCapacityProjects()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: GeneralSettingsFixtures.base)
		)
		let launch = FakeLaunchAtLoginService(isEnabled: false)
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			launch: launch
		)

		#expect(model.launchAtLoginEnabled)
		#expect(launch.setCalls == [true])
		#expect(!model.alwaysPastePlainText)
		#expect(model.fileStorageMode == .reference)
		#expect(!model.pasteImagesAsFiles)
		#expect(!model.soundEffectsEnabled)
		#expect(model.showMenuBarIcon)
		#expect(model.showPutDuringScreenSharing)
		#expect(model.historyCapacity == 1_000)
		#expect(model.historyCapacityIndex == 1)
		#expect(try store.launchAtLogin())
		#expect(try !store.alwaysPastePlainText())
		#expect(try store.fileStorageMode() == .reference)
		#expect(try !store.pasteImagesAsFiles())
		#expect(try !store.soundEffectsEnabled())
		#expect(try store.showMenuBarIcon())
		#expect(try store.showPutDuringScreenSharing())

		let baseline = try store.projectionSnapshot()
		model.setLaunchAtLoginEnabled(false)
		model.setAlwaysPastePlainText(true)
		model.setFileStorageMode(.storeCopies)
		model.setPasteImagesAsFiles(true)
		model.setSoundEffectsEnabled(true)
		model.setShowMenuBarIcon(false)
		model.setShowPutDuringScreenSharing(false)
		#expect(try store.projectionSnapshot() == baseline)

		model.setHistoryCapacity(10_000)
		#expect(try store.projectionSnapshot().historyCapacity == 10_000)

		let reloaded = GeneralSettingsFixtures.makeModel(
			store: store,
			launch: launch
		)
		#expect(!reloaded.launchAtLoginEnabled)
		#expect(reloaded.alwaysPastePlainText)
		#expect(reloaded.fileStorageMode == .storeCopies)
		#expect(reloaded.pasteImagesAsFiles)
		#expect(reloaded.soundEffectsEnabled)
		#expect(!reloaded.showMenuBarIcon)
		#expect(!reloaded.showPutDuringScreenSharing)
		#expect(reloaded.historyCapacity == 10_000)
	}

	@Test func launchAtLoginUsesServiceAndReflectsActualAndFailedStatus() throws
	{
		let store = try StorageFixtures.makeStore()
		let service = FakeLaunchAtLoginService(isEnabled: false)
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			launch: service
		)
		#expect(model.launchAtLoginEnabled)
		#expect(service.setCalls == [true])

		model.setLaunchAtLoginEnabled(false)
		#expect(!model.launchAtLoginEnabled)
		#expect(service.setCalls == [true, false])
		#expect(try !store.launchAtLogin())

		model.setLaunchAtLoginEnabled(true)
		#expect(model.launchAtLoginEnabled)
		#expect(service.setCalls == [true, false, true])

		let failingStore = try StorageFixtures.makeStore()
		let failing = FakeLaunchAtLoginService(isEnabled: false)
		failing.failsSet = true
		let failingModel = GeneralSettingsFixtures.makeModel(
			store: failingStore,
			launch: failing
		)
		#expect(!failingModel.launchAtLoginEnabled)
		#expect(try !failingStore.launchAtLogin())
		failingModel.setLaunchAtLoginEnabled(true)
		#expect(!failingModel.launchAtLoginEnabled)

		let storedStore = try StorageFixtures.makeStore()
		try storedStore.setLaunchAtLogin(true)
		let offService = FakeLaunchAtLoginService(isEnabled: false)
		let reflected = GeneralSettingsFixtures.makeModel(
			store: storedStore,
			launch: offService
		)
		#expect(!reflected.launchAtLoginEnabled)
		#expect(try !storedStore.launchAtLogin())
		#expect(offService.setCalls.isEmpty)
	}

	@Test func menuBarVisibilityCallbackPersistsWhileHotKeysStayIndependent()
		throws
	{
		let store = try StorageFixtures.makeStore()
		let recorder = VisibilityRecorder()
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onMenuBarVisibilityChange: { recorder.record($0) }
		)
		let registrar = FakeHotKeyRegistrar()
		var activated = 0
		registrar.register(
			binding: .activatePutDefault,
			id: GlobalHotKeyID.activatePut
		) {
			activated += 1
		}

		#expect(model.showMenuBarIcon)
		model.setShowMenuBarIcon(false)
		#expect(!model.showMenuBarIcon)
		#expect(try !store.showMenuBarIcon())
		#expect(recorder.values == [false])
		model.setShowMenuBarIcon(true)
		#expect(try store.showMenuBarIcon())
		#expect(recorder.values == [false, true])

		registrar.fire(id: GlobalHotKeyID.activatePut)
		#expect(activated == 1)
		#expect(registrar.unregisteredIDs.isEmpty)
	}

	@Test func settingsTabsAndSyncPresentationMatchSpec() {
		#expect(
			SettingsTab.allCases.map(\.title)
				== ["General", "Shortcuts", "Rules", "Sync", "MCP", "Updates"]
		)
		#expect(SettingsTab.updates.rawValue == "updates")
		#expect(SettingsTab.resolve(rawValue: "updates") == .updates)
		#expect(SettingsTab.resolve(rawValue: "mcp") == .mcp)
		#expect(SettingsTab.resolve(rawValue: "retired-tab") == .general)
		#expect(
			UpdatePresentation.releaseHistoryURL.absoluteString
				== "https://github.com/BrandonRoehl/Put/releases"
		)
		#expect(SettingsTab.allCases.allSatisfy { !$0.symbolName.isEmpty })
		#expect(SyncSettingsPresentation.title == "Enable iCloud Sync")
		#expect(SyncSettingsPresentation.statusTitle == "Status")
		#expect(!SyncSettingsPresentation.defaultIsEnabled)
		#expect(SyncSettingsPresentation.showsAutomaticStatus)
		#expect(!SyncSettingsPresentation.showsSynchronizeNow)
		#expect(!SyncSettingsPresentation.showsLastSync)
		#expect(!SyncSettingsPresentation.showsTransferProgress)
		#expect(!SyncSettingsPresentation.showsConflictPrompt)
	}
}
