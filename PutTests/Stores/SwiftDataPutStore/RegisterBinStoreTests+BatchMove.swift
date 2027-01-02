import Carbon
import Foundation
import Testing

@testable import Put

extension RegisterBinStoreTests {
	@Test func batchMovePreservesInputOrderAtFrontAndRefreshesEntryTimes()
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
		let a = try saveText("A", on: historyID, entry: base, in: store)
		let b = try saveText(
			"B",
			on: historyID,
			entry: base.addingTimeInterval(1),
			in: store
		)
		let c = try saveText(
			"C",
			on: historyID,
			entry: base.addingTimeInterval(2),
			in: store
		)
		let d = try saveText(
			"D",
			on: historyID,
			entry: base.addingTimeInterval(3),
			in: store
		)
		let existing = try saveText(
			"Existing",
			on: custom.id,
			entry: base.addingTimeInterval(4),
			in: store
		)
		let captures = Dictionary(
			uniqueKeysWithValues: [a, b, c, d, existing].map {
				($0.id, $0.captureTime)
			}
		)
		let moveTime = base.addingTimeInterval(30)

		try store.moveRegisters(
			ids: [b.id, d.id, a.id],
			toRegisterBin: custom.id,
			at: moveTime,
			accessible: [historyID, custom.id]
		)
		let destination = try store.registers(onRegisterBin: custom.id)
		#expect(destination.map(\.id) == [b.id, d.id, a.id, existing.id])
		#expect(
			destination.allSatisfy { register in
				register.captureTime == (captures[register.id] ?? nil)
			}
		)
		let movedEntries = destination.prefix(3).compactMap(\.entryTime)
		#expect(movedEntries[0] == moveTime)
		#expect(movedEntries[0] > movedEntries[1])
		#expect(movedEntries[1] > movedEntries[2])
		#expect(movedEntries[2] > existing.entryTime!)
		#expect(try store.clipboardHistoryRegisters().map(\.id) == [c.id])
		#expect(try store.registers().allSatisfy { $0.registerBinID != nil })
	}

	@Test
	func batchMoveIgnoresRegistersAlreadyInDestinationAndRefreshesOnlyMoved()
		throws
	{
		let store = try makeStoreWithHistory()
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .orange,
			at: base
		)
		let existing = try saveText(
			"Existing",
			on: custom.id,
			entry: base.addingTimeInterval(5),
			in: store
		)
		let first = try saveText("First", on: historyID, entry: base, in: store)
		let second = try saveText(
			"Second",
			on: historyID,
			entry: base.addingTimeInterval(1),
			in: store
		)
		let moveTime = base.addingTimeInterval(30)

		let moved = try store.moveRegisters(
			ids: [existing.id, second.id, first.id],
			toRegisterBin: custom.id,
			at: moveTime,
			accessible: [historyID, custom.id]
		)

		#expect(moved == [second.id, first.id])
		let destination = try store.registers(onRegisterBin: custom.id)
		#expect(destination.map(\.id) == [second.id, first.id, existing.id])
		#expect(destination[2] == existing)
		#expect(destination[0].captureTime == second.captureTime)
		#expect(destination[1].captureTime == first.captureTime)
		#expect(destination[0].entryTime == moveTime)
		#expect(destination[1].entryTime! < destination[0].entryTime!)
		#expect(destination[1].entryTime! > existing.entryTime!)
		#expect(try store.clipboardHistoryRegisters().isEmpty)
	}

	@Test func batchMoveIntoHistoryAppliesCapacityEvictionToOldestEntered()
		throws
	{
		let store = try makeStoreWithHistory()
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .red,
			at: base
		)
		try store.setSetting("2", forKey: HistoryCapacity.settingKey)
		let oldHistory = try saveText(
			"Old History",
			on: historyID,
			entry: base,
			in: store
		)
		let newerHistory = try saveText(
			"Newer History",
			on: historyID,
			entry: base.addingTimeInterval(1),
			in: store
		)
		let first = try saveText(
			"First",
			on: custom.id,
			entry: base.addingTimeInterval(10),
			in: store
		)
		let second = try saveText(
			"Second",
			on: custom.id,
			entry: base.addingTimeInterval(11),
			in: store
		)
		let third = try saveText(
			"Third",
			on: custom.id,
			entry: base.addingTimeInterval(12),
			in: store
		)
		let moveTime = base.addingTimeInterval(100)

		let moved = try store.moveRegisters(
			ids: [first.id, second.id, third.id],
			toRegisterBin: historyID,
			at: moveTime,
			accessible: [historyID, custom.id]
		)

		#expect(moved == [first.id, second.id, third.id])
		#expect(
			try store.clipboardHistoryRegisters().map(\.id) == [
				first.id, second.id,
			]
		)
		#expect(try store.register(id: oldHistory.id) == nil)
		#expect(try store.register(id: newerHistory.id) == nil)
		#expect(try store.register(id: third.id) == nil)
		#expect(try store.registers(onRegisterBin: custom.id).isEmpty)
	}
}
