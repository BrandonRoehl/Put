import Foundation
import Testing

@testable import Put

extension HistoryCapacityAtomicityTests {
	@Test func loweringCapacityEvictsOldestEntrantsAndPreservesOrderAndCustoms()
		throws
	{
		let (store, customID) = try makeStore(historyCount: 105)
		let customBefore = try store.registers(onRegisterBin: customID)
		let allBefore = try store.registers()
		let expectedEvictedIDs = Set(
			allBefore
				.filter { $0.registerBinID == historyID }
				.sorted {
					($0.entryTime ?? .distantPast)
						> ($1.entryTime ?? .distantPast)
				}
				.suffix(5)
				.map(\.id)
		)

		try store.setHistoryCapacity(100)

		#expect(try store.historyCapacity() == 100)
		#expect(
			try StorageFixtures.persistedSetting(
				forKey: HistoryCapacity.settingKey,
				of: store
			) == "100"
		)
		let history = try store.clipboardHistoryRegisters()
		#expect(history.count == 100)
		#expect(history.first?.text == "history 104")
		#expect(history.last?.text == "history 5")
		#expect(
			history.map(\.text) == (5..<105).reversed().map { "history \($0)" }
		)
		#expect(Set(history.map(\.id)).isDisjoint(with: expectedEvictedIDs))
		for id in expectedEvictedIDs {
			#expect(try store.register(id: id) == nil)
		}
		let persisted = try StorageFixtures.persistedRegisters(of: store)
		#expect(persisted == (try store.registers()))
		#expect(try store.registers(onRegisterBin: customID) == customBefore)
		#expect(try store.registers(onRegisterBin: customID).count == 3)
	}

	@Test func equalEntryTimesEvictHighestIdentityAndKeepRegisterBinOrder()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let ids = (0..<105).map { index in
			UUID(
				uuidString: String(
					format: "30000000-0000-0000-0000-%012d",
					index
				)
			)!
		}
		for (index, id) in ids.enumerated() {
			try store.saveRegister(
				RegisterSnapshot(
					id: id,
					registerBinID: historyID,
					kind: .text,
					text: "equal \(index)",
					isSyncEligible: true,
					captureTime: base,
					entryTime: base,
					updatedAt: base
				)
			)
		}

		try store.setHistoryCapacity(100)

		#expect(
			try store.clipboardHistoryRegisters().map(\.id)
				== Array(ids.prefix(100))
		)
		for id in ids.suffix(5) {
			#expect(try store.register(id: id) == nil)
		}
	}

	@Test
	func
		raisingCapacityOnlyUpdatesStoredLimitAndLeavesRegistersAndBoardsUnchanged()
		throws
	{
		let (store, customID) = try makeStore(historyCount: 5, customCount: 2)
		try store.setHistoryCapacity(100)
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)

		try store.setHistoryCapacity(1_000)

		#expect(try store.historyCapacity() == 1_000)
		#expect(
			try StorageFixtures.persistedSetting(
				forKey: HistoryCapacity.settingKey,
				of: store
			) == "1000"
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store) == registersBefore
		)
		#expect(
			try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore
		)
		#expect(try store.registers(onRegisterBin: customID).count == 2)
	}

	@Test func invalidCapacityLeavesPreviousCapacityAndAllStateUnchanged()
		throws
	{
		let (store, _) = try makeStore(historyCount: 105)
		try store.setHistoryCapacity(100)
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
		let settingBefore = try StorageFixtures.persistedSetting(
			forKey: HistoryCapacity.settingKey,
			of: store
		)

		#expect(throws: PutStoreError.invalidHistoryCapacity(250)) {
			try store.setHistoryCapacity(250)
		}

		#expect(try store.historyCapacity() == 100)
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
	}
}
