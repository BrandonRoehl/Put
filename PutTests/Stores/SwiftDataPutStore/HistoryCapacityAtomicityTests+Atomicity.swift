import Foundation
import Testing

@testable import Put

private enum CapacitySaveError: Error, Equatable {
	case failed
}

extension HistoryCapacityAtomicityTests {
	@Test func failedLoweringRollsBackSettingAndStagedEvictions() throws {
		let (store, customID) = try makeStore(historyCount: 105)
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
		let settingBefore = try StorageFixtures.persistedSetting(
			forKey: HistoryCapacity.settingKey,
			of: store
		)
		#expect(try store.historyCapacity() == 1_000)
		store.injectedSaveFailure = CapacitySaveError.failed

		#expect(throws: CapacitySaveError.failed) {
			try store.setHistoryCapacity(100)
		}

		#expect(store.injectedSaveFailure == nil)
		#expect(try store.historyCapacity() == 1_000)
		#expect(
			try StorageFixtures.persistedSetting(
				forKey: HistoryCapacity.settingKey,
				of: store
			) == settingBefore
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store) == registersBefore
		)
		#expect(
			try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore
		)
		#expect(try store.registers() == registersBefore)
		let history = try store.clipboardHistoryRegisters()
		#expect(history.count == 105)
		#expect(history.first?.text == "history 104")
		#expect(history.last?.text == "history 0")
		#expect(try store.registers(onRegisterBin: customID).count == 3)
	}

	@Test func failedRaisingRollsBackStagedCapacitySetting() throws {
		let (store, _) = try makeStore(historyCount: 5, customCount: 2)
		try store.setHistoryCapacity(100)
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		store.injectedSaveFailure = CapacitySaveError.failed

		#expect(throws: CapacitySaveError.failed) {
			try store.setHistoryCapacity(1_000)
		}

		#expect(try store.historyCapacity() == 100)
		#expect(
			try StorageFixtures.persistedSetting(
				forKey: HistoryCapacity.settingKey,
				of: store
			) == "100"
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store) == registersBefore
		)
	}

	@Test func evictionFetchesOnlyHistoryOverflowInBoundedQuery() throws {
		let (store, _) = try makeStore(historyCount: 105)
		var limits: [Int?] = []
		var resultCounts: [Int] = []
		store.registerFetchObserver = { descriptor, resultCount in
			limits.append(descriptor.fetchLimit)
			resultCounts.append(resultCount)
		}

		try store.setHistoryCapacity(100)

		#expect(limits == [5])
		#expect(resultCounts == [5])
	}

	@Test func explicitTrimAndLocalAdmissionKeepSingleEvictionOrder() throws {
		let (store, customID) = try makeStore(historyCount: 105)
		try store.setHistoryCapacity(100)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)

		#expect(try store.trimClipboardHistory(at: base).isEmpty)
		#expect(try store.clipboardHistoryRegisters().count == 100)

		let newest = register(
			text: "newest",
			on: historyID,
			at: base.addingTimeInterval(500)
		)
		try store.saveRegister(newest)

		let history = try store.clipboardHistoryRegisters()
		#expect(history.count == 100)
		#expect(history.first?.id == newest.id)
		#expect(history.last?.text == "history 6")
		#expect(try store.registers(onRegisterBin: customID).count == 3)
		#expect(
			try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store)
				== (try store.registers())
		)
	}
}
