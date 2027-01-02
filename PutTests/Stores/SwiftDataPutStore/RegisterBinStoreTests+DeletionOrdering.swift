import Foundation
import Testing

@testable import Put

extension RegisterBinStoreTests {
	@Test(arguments: [0.0, -0.0005, 60.0])
	func deletingCustomRegisterBinOrdersArrivalsAheadOfHistoryClock(
		offset: Double
	) throws {
		let store = try makeStoreWithHistory()
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .pink,
			at: base
		)
		let existing = try saveText(
			"Existing",
			on: historyID,
			entry: base.addingTimeInterval(offset),
			capture: base.addingTimeInterval(-50),
			in: store
		)
		let a = try saveText(
			"A",
			on: custom.id,
			entry: base.addingTimeInterval(3),
			capture: base.addingTimeInterval(-30),
			in: store
		)
		let b = try saveText(
			"B",
			on: custom.id,
			entry: base.addingTimeInterval(2),
			capture: base.addingTimeInterval(-20),
			in: store
		)
		let c = try saveText(
			"C",
			on: custom.id,
			entry: base.addingTimeInterval(1),
			capture: base.addingTimeInterval(-10),
			in: store
		)

		try store.deleteCustomRegisterBin(id: custom.id, at: base)

		#expect(try store.registerBin(id: custom.id) == nil)
		let history = try store.clipboardHistoryRegisters()
		#expect(history.map(\.id) == [a.id, b.id, c.id, existing.id])
		let entries = history.compactMap(\.entryTime)
		#expect(entries[0] > entries[1])
		#expect(entries[1] > entries[2])
		#expect(entries[2] > existing.entryTime!)
		#expect(entries[0] >= base)
		#expect(history[3] == existing)
		#expect(
			history.map(\.captureTime)
				== [a, b, c, existing].map(\.captureTime)
		)
		let expectedIDs = [a.id, b.id, c.id, existing.id]
		#expect(
			try StorageFixtures.persistedRegisters(of: store).map(\.id)
				== expectedIDs
		)
		let projection = try store.projectionSnapshot()
		#expect(projection.registers.map(\.id) == expectedIDs)
		#expect(
			projection.registers.prefix(3).allSatisfy {
				$0.registerBinID == historyID
			}
		)
		#expect(projection.registerBins.map(\.id) == [historyID])
	}

	@Test
	func
		deletingNonemptyRegisterBinAtCapacityKeepsIncomingAheadOfFutureHistory()
		throws
	{
		let store = try makeStoreWithHistory()
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .gray,
			at: base
		)
		_ = try seedFutureHistory(
			100,
			entry: base.addingTimeInterval(60),
			in: store
		)
		try store.setSetting("100", forKey: HistoryCapacity.settingKey)
		let a = try saveText(
			"A",
			on: custom.id,
			entry: base.addingTimeInterval(3),
			capture: base.addingTimeInterval(-30),
			in: store
		)
		let b = try saveText(
			"B",
			on: custom.id,
			entry: base.addingTimeInterval(2),
			capture: base.addingTimeInterval(-20),
			in: store
		)
		let c = try saveText(
			"C",
			on: custom.id,
			entry: base.addingTimeInterval(1),
			capture: base.addingTimeInterval(-10),
			in: store
		)

		try store.deleteCustomRegisterBin(id: custom.id, at: base)

		let expected = [a.id, b.id, c.id] + (0..<97).map(orderedID)
		#expect(try store.registerBin(id: custom.id) == nil)
		let history = try store.clipboardHistoryRegisters()
		#expect(history.map(\.id) == expected)
		#expect(
			history.prefix(3).map(\.captureTime)
				== [a, b, c].map(\.captureTime)
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store).map(\.id)
				== expected
		)
		#expect(try store.registers().count == 100)
		for index in 97..<100 {
			#expect(try store.register(id: orderedID(index)) == nil)
		}
		let projection = try store.projectionSnapshot()
		#expect(projection.registers.map(\.id) == expected)
		#expect(
			projection.registers.prefix(3).allSatisfy {
				$0.registerBinID == historyID
			}
		)
		#expect(projection.registerBins.map(\.id) == [historyID])
	}
}
