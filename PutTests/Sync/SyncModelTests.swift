import Foundation
import Testing

@testable import Put

struct SyncModelTests {
	@Test func defaultOffAndAvailableEnableTogglesOnAndOffPersisted()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let container = store.container
		let factory = SyncTestTransportFactory()
		let checker = FakeCloudAccountChecker()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory,
			checker: checker
		)

		#expect(!model.isEnabled)
		#expect(model.status == .off)
		#expect(try !store.iCloudSyncEnabled())

		await model.setEnabled(true)
		#expect(model.isEnabled)
		#expect(model.status == .on)
		#expect(checker.checkCount == 1)
		#expect(try store.iCloudSyncEnabled())
		#expect(store.container === container)
		#expect(try store.registers().count == 3)
		#expect(factory.transports.count == 1)
		#expect(factory.transports[0].uploads.count == 1)
		let uploaded = try #require(factory.transports[0].uploads.first)
		#expect(uploaded.historyCapacity == 100)
		#expect(
			uploaded.registers.contains {
				$0.id == StorageFixtures.historyRegisterID
			}
		)
		#expect(
			uploaded.registers.contains {
				$0.id == StorageFixtures.customRegisterID
			}
		)
		#expect(
			!uploaded.registers.contains {
				$0.id == StorageFixtures.localOnlyRegisterID
			}
		)

		await model.setEnabled(false)
		#expect(!model.isEnabled)
		#expect(model.status == .off)
		#expect(try !store.iCloudSyncEnabled())
		#expect(factory.transports[0].stopCount == 1)
		#expect(store.container === container)
		#expect(try store.registers().count == 3)
	}
}
