import Foundation
import Testing

@testable import Put

extension SyncCapacityAndClearTests {
	@Test
	func clearHistoryDeletesOnlyHistoryPropagatesEligibleAndLeavesCustoms()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let factory = SyncTestTransportFactory()
		let (syncModel, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
		await syncModel.setEnabled(true)
		let transport = try #require(factory.transports.first)
		#expect(
			transport.remoteSnapshot.registers.contains {
				$0.id == StorageFixtures.historyRegisterID
			}
		)
		#expect(
			!transport.remoteSnapshot.registers.contains {
				$0.id == StorageFixtures.localOnlyRegisterID
			}
		)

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
		#expect(
			!projected.registers.contains {
				$0.id == StorageFixtures.historyRegisterID
			}
		)
		#expect(
			!projected.registers.contains {
				$0.id == StorageFixtures.localOnlyRegisterID
			}
		)
		#expect(
			projected.registers.contains {
				$0.id == StorageFixtures.customRegisterID
			}
		)
		#expect(
			projected.registerBins.contains {
				$0.id == StorageFixtures.customBoardID
			}
		)
	}
}
