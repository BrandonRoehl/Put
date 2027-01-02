import Foundation
import Testing

@testable import Put

extension SearchCreateIntentTests {
	@Test func failedCreateIntentsSurfaceStorageFailureWithoutRefreshOrSave()
		throws
	{
		let store = try IntentFixtures.makeStore()
		let service = PutIntentService(store: store, now: { self.base })
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }

		store.injectedSaveFailure = IntentSaveFailure()
		#expect(throws: PutIntentError.storageFailure) {
			try service.createTextRegister(text: "failed text")
		}
		#expect(refreshCount == 0)
		#expect(try store.registers().isEmpty)

		store.injectedSaveFailure = IntentSaveFailure()
		#expect(throws: PutIntentError.storageFailure) {
			try service.createLinkRegister(urlString: "https://example.com")
		}
		#expect(refreshCount == 0)
		#expect(try store.registers().isEmpty)
	}

	@Test func createIntentFailuresDoNotRefreshOrSave() throws {
		let store = try StorageFixtures.makeStore()
		let services = PutAppServices(store: store, now: { self.base })
		var reloadCount = 0
		var syncCount = 0
		services.configureRefreshHooks(
			reloadOverlay: { reloadCount += 1 },
			refreshSync: { syncCount += 1 },
			presentOverlay: {}
		)

		#expect(throws: PutIntentError.blankText) {
			try CreateTextRegisterIntent.resolve(
				text: "   ",
				registerBin: nil,
				services: services
			)
		}
		let relative = try #require(URL(string: "relative/path"))
		#expect(throws: PutIntentError.relativeURL) {
			try CreateLinkRegisterIntent.resolve(
				url: relative,
				registerBin: nil,
				services: services
			)
		}
		store.injectedSaveFailure = IntentSaveFailure()
		#expect(throws: PutIntentError.storageFailure) {
			try CreateTextRegisterIntent.resolve(
				text: "save fails",
				registerBin: nil,
				services: services
			)
		}
		#expect(try store.registers().isEmpty)
		#expect(services.isPrepared)
		#expect(reloadCount == 0)
		#expect(syncCount == 0)
	}
}
