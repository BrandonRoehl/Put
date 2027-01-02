import Foundation
import Testing

@testable import Put

extension GeneralSettingsCapacityTests {
	@Test func cancellingProposalLeavesCommittedCapacityAndHistoryUntouched()
		throws
	{
		let store = try seededStore(historyCount: 101)
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		var dataChanges = 0
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { dataChanges += 1 }
		)
		let proposal = model.requestHistoryCapacityChange(
			to: 100,
			syncEnabled: true
		)
		#expect(confirmationValue(from: proposal)?.isDestructive == true)

		// Cancel discards the proposal without committing or trimming.
		#expect(model.historyCapacity == 1_000)
		#expect(model.historyCapacityIndex == 1)
		#expect(dataChanges == 0)
		#expect(try store.historyCapacity() == 1_000)
		#expect(
			try StorageFixtures.persistedRegisters(of: store)
				== registersBefore
		)
		#expect(
			try StorageFixtures.persistedSetting(
				forKey: HistoryCapacity.settingKey,
				of: store
			) == nil
		)
	}
}
