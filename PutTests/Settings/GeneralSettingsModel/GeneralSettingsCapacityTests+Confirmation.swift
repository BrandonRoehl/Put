import Foundation
import Testing

@testable import Put

extension GeneralSettingsCapacityTests {
	@Test func concurrentRemoteCapacityRefreshInvalidatesStaleProposal()
		throws
	{
		let store = try seededStore(historyCount: 101)
		var dataChanges = 0
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { dataChanges += 1 }
		)
		let confirmation = try #require(
			confirmationValue(
				from: model.requestHistoryCapacityChange(
					to: 100,
					syncEnabled: false
				)
			)
		)
		try store.applyRemoteHistoryCapacity(
			10_000,
			updatedAt: base.addingTimeInterval(100)
		)
		model.refreshFromStore()
		let revisionAfterRemote = store.projectionRevision

		#expect(model.historyCapacity == 10_000)
		#expect(
			model.confirmHistoryCapacityChange(
				confirmation,
				syncEnabled: false
			) == .staleProposal
		)
		#expect(model.historyCapacity == 10_000)
		#expect(dataChanges == 0)
		#expect(store.projectionRevision == revisionAfterRemote)
		#expect(try store.clipboardHistoryRegisters().count == 101)

		let fresh = try #require(
			confirmationValue(
				from: model.requestHistoryCapacityChange(
					to: 100,
					syncEnabled: false
				)
			)
		)
		#expect(fresh.committedCount == 10_000)
		#expect(
			model.confirmHistoryCapacityChange(
				fresh,
				syncEnabled: false
			) == .committed
		)
		#expect(model.historyCapacity == 100)
		#expect(dataChanges == 1)
		#expect(try store.clipboardHistoryRegisters().count == 100)
	}

	@Test func confirmationRechecksLocalCountAndSyncStateBeforeCommitting()
		throws
	{
		let store = try seededStore(historyCount: 101)
		var dataChanges = 0
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { dataChanges += 1 }
		)
		let initial = try #require(
			confirmationValue(
				from: model.requestHistoryCapacityChange(
					to: 100,
					syncEnabled: false
				)
			)
		)
		_ = try GeneralSettingsFixtures.saveText(
			"item 101",
			on: RegisterBinIdentifiers.clipboardHistory,
			at: base.addingTimeInterval(200),
			in: store
		)

		let countChanged = try #require(
			confirmationValue(
				from: model.confirmHistoryCapacityChange(
					initial,
					syncEnabled: false
				)
			)
		)
		#expect(countChanged.localCount == 102)
		#expect(countChanged.localRemovalCount == 2)
		#expect(dataChanges == 0)
		#expect(try store.clipboardHistoryRegisters().count == 102)

		let syncChanged = try #require(
			confirmationValue(
				from: model.confirmHistoryCapacityChange(
					countChanged,
					syncEnabled: true
				)
			)
		)
		#expect(syncChanged.syncEnabled)
		#expect(syncChanged.localRemovalCount == 2)
		#expect(dataChanges == 0)
		#expect(try store.clipboardHistoryRegisters().count == 102)

		#expect(
			model.confirmHistoryCapacityChange(
				syncChanged,
				syncEnabled: true
			) == .committed
		)
		#expect(model.historyCapacity == 100)
		#expect(dataChanges == 1)
		let history = try store.clipboardHistoryRegisters()
		#expect(history.count == 100)
		#expect(history.first?.text == "item 101")
		#expect(history.last?.text == "item 2")
	}

	@Test func failedStagedSaveKeepsCommittedCapacityAndStateForRetry()
		throws
	{
		let store = try seededStore(historyCount: 101)
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
		var dataChanges = 0
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { dataChanges += 1 }
		)
		let confirmation = try #require(
			confirmationValue(
				from: model.requestHistoryCapacityChange(
					to: 100,
					syncEnabled: false
				)
			)
		)
		store.injectedSaveFailure = CapacityProposalError.failed

		#expect(
			model.confirmHistoryCapacityChange(
				confirmation,
				syncEnabled: false
			) == .failed
		)

		#expect(model.historyCapacity == 1_000)
		#expect(model.historyCapacityIndex == 1)
		#expect(dataChanges == 0)
		#expect(store.injectedSaveFailure == nil)
		#expect(try store.historyCapacity() == 1_000)
		#expect(
			try StorageFixtures.persistedSetting(
				forKey: HistoryCapacity.settingKey,
				of: store
			) == nil
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store)
				== registersBefore
		)
		#expect(
			try StorageFixtures.persistedRegisterBins(of: store)
				== boardsBefore
		)

		#expect(
			model.confirmHistoryCapacityChange(
				confirmation,
				syncEnabled: false
			) == .committed
		)
		#expect(model.historyCapacity == 100)
		#expect(dataChanges == 1)
		#expect(try store.clipboardHistoryRegisters().count == 100)
	}
}
