import Foundation
import Testing

@testable import Put

struct MoveRegisterIntentTests {
	let historyID = RegisterBinIdentifiers.clipboardHistory

	@Test func moveRegisterRefreshesEntryPreservesCaptureAndNotifiesOnce()
		throws
	{
		let store = try IntentFixtures.makeStore()
		let base = IntentFixtures.baseTime
		let work = try store.createRegisterBin(
			name: "Work",
			color: .blue,
			at: base
		)
		let registerID = UUID()
		let captured = base.addingTimeInterval(5)
		try IntentFixtures.saveRegister(
			in: store,
			id: registerID,
			on: historyID,
			kind: .text,
			text: "Move me",
			sourceAppName: "Notes",
			captureTime: captured,
			entryTime: base.addingTimeInterval(10),
			updatedAt: base.addingTimeInterval(10)
		)
		let service = PutIntentService(store: store)
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }
		let moveTime = base.addingTimeInterval(100)

		let moved = try service.moveRegister(
			id: registerID,
			toRegisterBin: work.id,
			at: moveTime
		)

		#expect(moved.id == registerID)
		#expect(moved.registerBinID == work.id)
		#expect(moved.text == "Move me")
		#expect(moved.kind == .text)
		#expect(moved.sourceAppName == "Notes")
		#expect(moved.entryTime == moveTime)
		#expect(moved.captureTime == captured)
		#expect(moved.updatedAt == moveTime)
		#expect(try store.register(id: registerID) == moved)
		#expect(try store.clipboardHistoryRegisters().isEmpty)
		#expect(
			try store.registers(onRegisterBin: work.id).map(\.id) == [
				registerID
			]
		)
		#expect(refreshCount == 1)
	}

	@Test func moveRegisterToSameRegisterBinIsIdempotentSuccess() throws {
		let store = try IntentFixtures.makeStore()
		let base = IntentFixtures.baseTime
		let work = try store.createRegisterBin(
			name: "Work",
			color: .green,
			at: base
		)
		let registerID = UUID()
		let entered = base.addingTimeInterval(10)
		try IntentFixtures.saveRegister(
			in: store,
			id: registerID,
			on: work.id,
			text: "Already here",
			captureTime: base.addingTimeInterval(2),
			entryTime: entered,
			updatedAt: entered
		)
		let before = try #require(try store.register(id: registerID))
		let service = PutIntentService(store: store)
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }

		let moved = try service.moveRegister(
			id: registerID,
			toRegisterBin: work.id,
			at: base.addingTimeInterval(100)
		)

		#expect(moved == before)
		#expect(try store.register(id: registerID) == before)
		#expect(
			try store.registers(onRegisterBin: work.id).map(\.id) == [
				registerID
			]
		)
		#expect(refreshCount == 1)
	}

	@Test func moveRegisterRejectsMissingRegisterAndRegisterBinWithoutRefresh()
		throws
	{
		let store = try IntentFixtures.makeStore()
		let base = IntentFixtures.baseTime
		let registerID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: registerID,
			on: historyID,
			text: "Stay put",
			entryTime: base
		)
		let before = try #require(try store.register(id: registerID))
		let service = PutIntentService(store: store)
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }

		let missingRegisterID = UUID()
		#expect(throws: PutIntentError.registerNotFound(missingRegisterID)) {
			try service.moveRegister(
				id: missingRegisterID,
				toRegisterBin: historyID,
				at: base.addingTimeInterval(10)
			)
		}
		let missingBoardID = UUID()
		#expect(throws: PutIntentError.registerBinNotFound(missingBoardID)) {
			try service.moveRegister(
				id: registerID,
				toRegisterBin: missingBoardID,
				at: base.addingTimeInterval(10)
			)
		}

		#expect(try store.register(id: registerID) == before)
		#expect(refreshCount == 0)
	}
}
