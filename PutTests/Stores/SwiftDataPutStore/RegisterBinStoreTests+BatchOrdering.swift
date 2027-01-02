import Foundation
import Testing

@testable import Put

extension RegisterBinStoreTests {
	@Test(arguments: [0.0, -0.0005, 60.0])
	func batchMoveOrdersThreeArrivalsAheadOfDestinationClock(offset: Double)
		throws
	{
		let store = try makeStoreWithHistory()
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .green,
			at: base
		)
		let destinationLatest = base.addingTimeInterval(offset)
		let existing = try saveText(
			"Existing",
			on: custom.id,
			entry: destinationLatest,
			capture: base.addingTimeInterval(-50),
			in: store
		)
		let a = try saveText(
			"A",
			on: historyID,
			entry: base.addingTimeInterval(-3),
			capture: base.addingTimeInterval(-40),
			in: store
		)
		let b = try saveText(
			"B",
			on: historyID,
			entry: base.addingTimeInterval(-2),
			capture: base.addingTimeInterval(-30),
			in: store
		)
		let c = try saveText(
			"C",
			on: historyID,
			entry: base.addingTimeInterval(-1),
			capture: base.addingTimeInterval(-20),
			in: store
		)

		try store.moveRegisters(
			ids: [a.id, b.id, c.id],
			toRegisterBin: custom.id,
			at: base,
			accessible: [historyID, custom.id]
		)

		let destination = try store.registers(onRegisterBin: custom.id)
		#expect(destination.map(\.id) == [a.id, b.id, c.id, existing.id])
		let entries = destination.compactMap(\.entryTime)
		#expect(entries.count == 4)
		#expect(entries[0] > entries[1])
		#expect(entries[1] > entries[2])
		#expect(entries[2] > existing.entryTime!)
		#expect(entries[0] >= base)
		#expect(destination[3] == existing)
		#expect(
			destination.prefix(3).map(\.captureTime)
				== [a, b, c].map(\.captureTime)
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store).map(\.id)
				== [a.id, b.id, c.id, existing.id]
		)
		let projection = try store.projectionSnapshot()
		#expect(
			projection.registers.map(\.id) == [
				a.id, b.id, c.id, existing.id,
			]
		)
		#expect(
			projection.registers.prefix(3).allSatisfy {
				$0.registerBinID == custom.id
			}
		)
	}

	@Test
	func batchMoveAtCapacityKeepsIncomingAheadOfFutureDatedHistory() throws {
		let store = try makeStoreWithHistory()
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let source = try store.createRegisterBin(
			name: "Source",
			color: .orange,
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
			on: source.id,
			entry: base.addingTimeInterval(-3),
			capture: base.addingTimeInterval(-30),
			in: store
		)
		let b = try saveText(
			"B",
			on: source.id,
			entry: base.addingTimeInterval(-2),
			capture: base.addingTimeInterval(-20),
			in: store
		)
		let c = try saveText(
			"C",
			on: source.id,
			entry: base.addingTimeInterval(-1),
			capture: base.addingTimeInterval(-10),
			in: store
		)

		try store.moveRegisters(
			ids: [a.id, b.id, c.id],
			toRegisterBin: historyID,
			at: base,
			accessible: [historyID, source.id]
		)

		let expected = [a.id, b.id, c.id] + (0..<97).map(orderedID)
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
		#expect(try store.registers(onRegisterBin: source.id).isEmpty)
	}

	@Test
	func batchMoveAtCapacityEvictsOldestFutureDatedHistoryFirst() throws {
		let store = try makeStoreWithHistory()
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let source = try store.createRegisterBin(
			name: "Source",
			color: .purple,
			at: base
		)
		_ = try seedFutureHistory(
			100,
			entry: base.addingTimeInterval(60),
			staggerBy: store.entryStep,
			in: store
		)
		try store.setSetting("100", forKey: HistoryCapacity.settingKey)
		let a = try saveText("A", on: source.id, entry: base, in: store)
		let b = try saveText("B", on: source.id, entry: base, in: store)
		let c = try saveText("C", on: source.id, entry: base, in: store)

		try store.moveRegisters(
			ids: [a.id, b.id, c.id],
			toRegisterBin: historyID,
			at: base,
			accessible: [historyID, source.id]
		)

		let expected =
			[a.id, b.id, c.id]
			+ (3..<100).reversed().map(orderedID)
		#expect(try store.clipboardHistoryRegisters().map(\.id) == expected)
		for index in 0..<3 {
			#expect(try store.register(id: orderedID(index)) == nil)
		}
		#expect(
			try StorageFixtures.persistedRegisters(of: store).map(\.id)
				== expected
		)
	}
}
