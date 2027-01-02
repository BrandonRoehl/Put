import Foundation
import Testing

@testable import Put

private enum GeneralSettingsCapacityError: Error, Equatable {
	case failed
}

struct GeneralSettingsCapacityTests {
	let base = GeneralSettingsFixtures.base

	func seededStore(historyCount: Int) throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		for index in 0..<historyCount {
			_ = try GeneralSettingsFixtures.saveText(
				"item \(index)",
				on: RegisterBinIdentifiers.clipboardHistory,
				at: base.addingTimeInterval(Double(index)),
				in: store
			)
		}
		return store
	}

	@Test func successfulCapacityChangeUpdatesDisplayAndEmitsOneDataChange()
		throws
	{
		let store = try seededStore(historyCount: 105)
		var dataChanges = 0
		var observedCapacity: Int?
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: {
				dataChanges += 1
				observedCapacity = try? store.historyCapacity()
			}
		)
		#expect(model.historyCapacity == 1_000)
		let request = model.requestHistoryCapacityChange(
			to: 100,
			syncEnabled: false
		)
		guard case .confirmationRequired(let confirmation) = request else {
			Issue.record("Expected confirmation for destructive reduction")
			return
		}
		#expect(dataChanges == 0)
		#expect(
			model.confirmHistoryCapacityChange(
				confirmation,
				syncEnabled: false
			) == .committed
		)

		#expect(model.historyCapacity == 100)
		#expect(model.historyCapacityIndex == 0)
		#expect(dataChanges == 1)
		#expect(observedCapacity == 100)
		#expect(try store.historyCapacity() == 100)
		#expect(try store.clipboardHistoryRegisters().count == 100)
		#expect(try StorageFixtures.persistedRegisters(of: store).count == 100)
	}

	@Test
	func failedCapacityChangeRefreshesDisplayFromCanonicalAndSkipsDataChange()
		throws
	{
		let store = try seededStore(historyCount: 105)
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
		var dataChanges = 0
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { dataChanges += 1 }
		)
		store.injectedSaveFailure = GeneralSettingsCapacityError.failed

		#expect(model.setHistoryCapacity(100) == .failed)

		#expect(model.historyCapacity == 1_000)
		#expect(model.historyCapacityIndex == 1)
		#expect(dataChanges == 0)
		#expect(try store.historyCapacity() == 1_000)
		#expect(
			try StorageFixtures.persistedRegisters(of: store) == registersBefore
		)
		#expect(
			try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore
		)
		#expect(
			try StorageFixtures.persistedSetting(
				forKey: HistoryCapacity.settingKey,
				of: store
			) == nil
		)
	}

	@Test func failedCapacityChangeRefreshesStaleDisplayFromCanonicalState()
		throws
	{
		let store = try seededStore(historyCount: 5)
		var dataChanges = 0
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { dataChanges += 1 }
		)
		#expect(model.historyCapacity == 1_000)
		try store.setHistoryCapacity(100)
		#expect(model.historyCapacity == 1_000)
		store.injectedSaveFailure = GeneralSettingsCapacityError.failed

		#expect(model.setHistoryCapacity(10_000) == .failed)

		#expect(model.historyCapacity == 100)
		#expect(model.historyCapacityIndex == 0)
		#expect(dataChanges == 0)
		#expect(try store.historyCapacity() == 100)
	}
}

extension GeneralSettingsCapacityTests {
	@Test func invalidStoredCapacityCannotAuthorizeReduction() throws {
		let store = try seededStore(historyCount: 1)
		try store.setHistoryCapacity(10_000)
		let model = GeneralSettingsFixtures.makeModel(store: store)
		try store.setSetting("9999", forKey: HistoryCapacity.settingKey)
		#expect(
			model.requestHistoryCapacityChange(to: 100, syncEnabled: false)
				== .failed
		)
		#expect(model.historyCapacity == 10_000)
		#expect(try store.historyCapacity() == 9_999)
	}
}
