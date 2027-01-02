import Carbon
import Foundation
import Testing

@testable import Put

extension RegisterBinStoreTests {
	@Test func singleMoveReassignsOwnershipInsertsFrontAndPreservesCaptureTime()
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
		let first = try saveText("First", on: historyID, entry: base, in: store)
		let second = try saveText(
			"Second",
			on: historyID,
			entry: base.addingTimeInterval(1),
			in: store
		)
		let third = try saveText(
			"Third",
			on: historyID,
			entry: base.addingTimeInterval(2),
			in: store
		)
		_ = try saveText(
			"Existing",
			on: custom.id,
			entry: base.addingTimeInterval(3),
			in: store
		)
		let moveTime = base.addingTimeInterval(20)

		let moved = try #require(
			try store.moveRegister(
				id: second.id,
				toRegisterBin: custom.id,
				at: moveTime
			)
		)
		#expect(moved.registerBinID == custom.id)
		#expect(moved.entryTime == moveTime)
		#expect(moved.captureTime == second.captureTime)
		#expect(moved.updatedAt == moveTime)
		#expect(try store.register(id: second.id)?.registerBinID == custom.id)
		#expect(
			try store.clipboardHistoryRegisters().map(\.id) == [
				third.id, first.id,
			]
		)
		#expect(
			try store.registers(onRegisterBin: custom.id).map(\.text) == [
				"Second", "Existing",
			]
		)

		let later = moveTime.addingTimeInterval(10)
		_ = try store.moveRegister(
			id: third.id,
			toRegisterBin: custom.id,
			at: later
		)
		#expect(
			try store.registers(onRegisterBin: custom.id).map(\.text) == [
				"Third", "Second", "Existing",
			]
		)

		let backTime = later.addingTimeInterval(10)
		_ = try store.moveRegister(
			id: second.id,
			toRegisterBin: historyID,
			at: backTime
		)
		#expect(
			try store.registers(onRegisterBin: custom.id).map(\.text) == [
				"Third", "Existing",
			]
		)
		let history = try store.clipboardHistoryRegisters()
		#expect(history.map(\.id) == [second.id, first.id])
		#expect(history.first?.captureTime == second.captureTime)
		#expect(history.first?.entryTime == backTime)
	}

	@Test func moveToHistoryEvictsOldestEnteredAndFailureIsPartialFree() throws
	{
		let store = try makeStoreWithHistory()
		let base = CaptureTestSupport.baseTime
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .blue,
			at: base
		)
		try store.setSetting("1", forKey: HistoryCapacity.settingKey)
		let history = try saveText(
			"History",
			on: historyID,
			entry: base,
			in: store
		)
		let moving = try saveText(
			"Moving",
			on: custom.id,
			entry: base.addingTimeInterval(1),
			in: store
		)
		let moveTime = base.addingTimeInterval(10)
		_ = try store.moveRegister(
			id: moving.id,
			toRegisterBin: historyID,
			at: moveTime
		)
		let historyAfter = try store.clipboardHistoryRegisters()
		#expect(historyAfter.map(\.id) == [moving.id])
		#expect(try store.register(id: history.id) == nil)
		#expect(historyAfter.first?.captureTime == moving.captureTime)
		#expect(historyAfter.first?.entryTime == moveTime)

		let valid = try saveText(
			"Valid",
			on: historyID,
			entry: base.addingTimeInterval(20),
			in: store
		)
		let missingID = UUID()
		let before = try #require(try store.register(id: valid.id))
		#expect(throws: PutStoreError.registerNotFound(missingID)) {
			try store.moveRegisters(
				ids: [valid.id, missingID],
				toRegisterBin: custom.id,
				at: base.addingTimeInterval(30),
				accessible: [historyID, custom.id]
			)
		}
		#expect(try store.register(id: valid.id) == before)
		let missingBoardID = UUID()
		#expect(throws: PutStoreError.registerBinNotFound(missingBoardID)) {
			try store.moveRegister(
				id: valid.id,
				toRegisterBin: missingBoardID,
				at: base.addingTimeInterval(30)
			)
		}
		#expect(try store.register(id: valid.id) == before)
	}
}
