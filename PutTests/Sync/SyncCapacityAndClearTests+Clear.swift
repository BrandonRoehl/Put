import Foundation
import Testing

@testable import Put

private enum SyncClearInjectedError: Error, Equatable {
	case failed
}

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
		let initialUpload = try #require(transport.uploads.last)
		#expect(
			initialUpload.registers.contains {
				$0.id == StorageFixtures.historyRegisterID
			}
		)
		#expect(
			!initialUpload.registers.contains {
				$0.id == StorageFixtures.localOnlyRegisterID
			}
		)
		#expect(
			initialUpload.registers.contains {
				$0.id == StorageFixtures.customRegisterID
			}
		)
		let syncedCopy = ClearClipboardHistoryCopy.message(
			syncEnabled: syncModel.isEnabled
		)
		#expect(
			syncedCopy.contains(
				"Sync-eligible Registers are also removed from other Macs"
			)
		)
		#expect(
			syncedCopy.contains(
				"Local-only Registers on other Macs are not removed"
			)
		)
		#expect(syncedCopy.contains("Custom Bins are untouched"))

		let general = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { syncModel.requestRefresh() }
		)
		let uploadsBeforeFailure = transport.uploads.count
		store.injectedSaveFailure = SyncClearInjectedError.failed

		#expect(general.clearClipboardHistory() == .failed)
		#expect(general.clearClipboardHistoryError != nil)
		#expect(transport.uploads.count == uploadsBeforeFailure)
		#expect(try store.clipboardHistoryRegisters().count == 2)
		#expect(try store.registerBin(id: StorageFixtures.customBoardID) != nil)
		#expect(try store.register(id: StorageFixtures.customRegisterID) != nil)

		#expect(general.clearClipboardHistory() == .cleared(2))
		#expect(general.clearClipboardHistoryError == nil)
		await syncModel.waitForRefresh()

		#expect(try store.clipboardHistoryRegisters().isEmpty)
		#expect(try store.registerBin(id: StorageFixtures.customBoardID) != nil)
		#expect(try store.register(id: StorageFixtures.customRegisterID) != nil)
		#expect(transport.uploads.count == uploadsBeforeFailure + 1)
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

	@Test
	func clearHistoryWithSyncOffExplainsLocalRemovalAndLeavesUploadUntouched()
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
		await syncModel.setEnabled(false)
		let transport = try #require(factory.transports.first)
		let uploadsBeforeClear = transport.uploads.count
		let uploadedBeforeClear = try #require(transport.uploads.last)
		#expect(
			uploadedBeforeClear.registers.contains {
				$0.id == StorageFixtures.historyRegisterID
			}
		)

		let localCopy = ClearClipboardHistoryCopy.message(
			syncEnabled: syncModel.isEnabled
		)
		#expect(localCopy.contains("removed on this Mac only"))
		#expect(localCopy.contains("Nothing is removed from other Macs"))
		#expect(localCopy.contains("Custom Bins are untouched"))

		let general = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { syncModel.requestRefresh() }
		)
		#expect(general.clearClipboardHistory() == .cleared(2))
		await syncModel.waitForRefresh()

		#expect(try store.clipboardHistoryRegisters().isEmpty)
		#expect(try store.register(id: StorageFixtures.customRegisterID) != nil)
		#expect(transport.uploads.count == uploadsBeforeClear)
		#expect(
			transport.remoteSnapshot.registers.contains {
				$0.id == StorageFixtures.historyRegisterID
			}
		)
		#expect(
			transport.remoteSnapshot.registers.contains {
				$0.id == StorageFixtures.customRegisterID
			}
		)
	}
}
