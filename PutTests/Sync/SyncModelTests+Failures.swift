import Foundation
import Testing

@testable import Put

extension SyncModelTests {
	@Test func unavailableSignedOutAndErrorRevertOffWithoutTransport()
		async throws
	{
		let cases: [CloudAccountAvailability] = [
			.noAccount, .unavailable, .error,
		]
		#expect(CloudAccountAvailability.signedOut == .noAccount)
		for availability in cases {
			let store = try StorageFixtures.makeStore()
			try StorageFixtures.seed(store)
			let container = store.container
			let before = try store.registers()
			let factory = SyncTestTransportFactory()
			let checker = FakeCloudAccountChecker(availability: availability)
			let (model, _) = SyncTestFixtures.makeModel(
				store: store,
				factory: factory,
				checker: checker
			)

			await model.setEnabled(true)
			#expect(!model.isEnabled)
			#expect(model.status == .iCloudUnavailable)
			#expect(model.status.label == "iCloud unavailable")
			#expect(checker.checkCount == 1)
			#expect(factory.transports.isEmpty)
			#expect(try !store.iCloudSyncEnabled())
			#expect(store.container === container)
			#expect(try store.registers() == before)
		}
	}

	@Test func transportSetupAndUploadFailuresRevertOffWithSetupStatus()
		async throws
	{
		let setupStore = try StorageFixtures.makeStore()
		try StorageFixtures.seed(setupStore)
		let setupFactory = SyncTestTransportFactory()
		setupFactory.failSetup = true
		let (setupModel, _) = SyncTestFixtures.makeModel(
			store: setupStore,
			factory: setupFactory
		)
		await setupModel.setEnabled(true)
		#expect(!setupModel.isEnabled)
		#expect(setupModel.status == .setupFailed)
		#expect(setupModel.status.label == "CloudKit container/setup failure")
		#expect(try !setupStore.iCloudSyncEnabled())
		#expect(try setupStore.registers().count == 3)

		let uploadStore = try StorageFixtures.makeStore()
		try StorageFixtures.seed(uploadStore)
		let uploadContainer = uploadStore.container
		let before = try uploadStore.registers()
		let uploadFactory = SyncTestTransportFactory()
		uploadFactory.configure = { $0.failUpload = true }
		let (uploadModel, _) = SyncTestFixtures.makeModel(
			store: uploadStore,
			factory: uploadFactory
		)
		await uploadModel.setEnabled(true)
		#expect(!uploadModel.isEnabled)
		#expect(uploadModel.status == .setupFailed)
		#expect(uploadFactory.transports.count == 1)
		#expect(uploadFactory.transports[0].stopCount == 1)
		#expect(try !uploadStore.iCloudSyncEnabled())
		#expect(uploadStore.container === uploadContainer)
		#expect(try uploadStore.registers() == before)
		#expect(try uploadStore.historyCapacity() == 100)
	}

	@Test func missingCloudKitEntitlementRevertsOffWithSetupFailureStatus()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let factory = SyncTestTransportFactory()
		let checker = FakeCloudAccountChecker(availability: .missingEntitlement)
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory,
			checker: checker
		)

		await model.setEnabled(true)
		#expect(!model.isEnabled)
		#expect(model.status == .setupFailed)
		#expect(factory.transports.isEmpty)
		#expect(try !store.iCloudSyncEnabled())
	}
}
