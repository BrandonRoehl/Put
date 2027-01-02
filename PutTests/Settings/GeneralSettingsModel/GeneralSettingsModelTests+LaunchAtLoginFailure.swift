import Foundation
import Testing

@testable import Put

private enum GeneralSettingsLaunchError: Error {
	case failed
}

extension GeneralSettingsModelTests {
	@Test func launchAtLoginSystemRefusalIsDistinctFromMirrorFailure()
		throws
	{
		let refusedStore = try StorageFixtures.makeStore()
		try refusedStore.setLaunchAtLogin(false)
		let refusedService = FakeLaunchAtLoginService(isEnabled: false)
		let refusedModel = GeneralSettingsFixtures.makeModel(
			store: refusedStore,
			launch: refusedService
		)
		refusedService.failsSet = true
		refusedModel.setLaunchAtLoginEnabled(true)
		#expect(!refusedModel.launchAtLoginEnabled)
		#expect(refusedService.setCalls == [true])
		#expect(
			refusedModel.preferenceSaveFailure?.kind == .launchAtLoginRefused
		)
		#expect(try !refusedStore.launchAtLogin())

		refusedService.failsSet = false
		refusedModel.retryFailedPreferenceSave()
		#expect(refusedModel.launchAtLoginEnabled)
		#expect(refusedService.setCalls == [true, true])
		#expect(refusedModel.preferenceSaveFailure == nil)
		#expect(try refusedStore.launchAtLogin())

		let store = try StorageFixtures.makeStore()
		try store.setLaunchAtLogin(false)
		let service = FakeLaunchAtLoginService(isEnabled: false)
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			launch: service
		)
		store.injectedSaveFailure = GeneralSettingsLaunchError.failed
		model.setLaunchAtLoginEnabled(true)
		#expect(service.setCalls == [true])
		#expect(service.isEnabled)
		#expect(model.launchAtLoginEnabled)
		#expect(model.preferenceSaveFailure?.kind == .launchAtLoginNotSaved)
		#expect(try !store.launchAtLogin())

		try store.setSoundEffectsEnabled(true)
		#expect(try !store.launchAtLogin())
		#expect(model.preferenceSaveFailure?.kind == .launchAtLoginNotSaved)

		model.retryFailedPreferenceSave()
		#expect(service.setCalls == [true])
		#expect(model.launchAtLoginEnabled)
		#expect(model.preferenceSaveFailure == nil)
		#expect(try store.launchAtLogin())

		let reloaded = GeneralSettingsFixtures.makeModel(
			store: store,
			launch: service
		)
		#expect(reloaded.launchAtLoginEnabled)
		#expect(reloaded.preferenceSaveFailure == nil)
		#expect(service.setCalls == [true])
	}

	@Test func launchAtLoginInitMirrorFailureCanBeRetried() throws {
		let store = try StorageFixtures.makeStore()
		let service = FakeLaunchAtLoginService(isEnabled: false)
		store.injectedSaveFailure = GeneralSettingsLaunchError.failed
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			launch: service
		)
		#expect(service.setCalls == [true])
		#expect(model.launchAtLoginEnabled)
		#expect(model.preferenceSaveFailure?.kind == .launchAtLoginNotSaved)
		#expect(
			try store.setting(forKey: GeneralSettingKeys.launchAtLogin) == nil
		)

		model.retryFailedPreferenceSave()
		#expect(service.setCalls == [true])
		#expect(model.preferenceSaveFailure == nil)
		#expect(try store.launchAtLogin())
		#expect(
			try store.setting(forKey: GeneralSettingKeys.launchAtLogin)
				== "true"
		)
	}

	@Test func launchAtLoginInitRefusalIsReported() throws {
		let store = try StorageFixtures.makeStore()
		let service = FakeLaunchAtLoginService(isEnabled: false)
		service.failsSet = true
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			launch: service
		)
		#expect(!model.launchAtLoginEnabled)
		#expect(model.preferenceSaveFailure?.kind == .launchAtLoginRefused)
		#expect(try !store.launchAtLogin())
	}
}
