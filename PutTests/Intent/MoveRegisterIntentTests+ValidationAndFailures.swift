import Foundation
import Testing

@testable import Put

extension MoveRegisterIntentTests {
	@Test func moveRegisterRejectsLockedDestinationAndInaccessibleSource()
		throws
	{
		let store = try IntentFixtures.makeStore()
		let base = IntentFixtures.baseTime
		let access = FakeRegisterBinAccess()
		let accessible = try store.createRegisterBin(
			name: "Work",
			color: .blue,
			at: base
		)
		let locked = try store.createRegisterBin(
			name: "Locked",
			color: .red,
			at: base
		)
		access.lockedBoardIDs.insert(locked.id)
		let registerID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: registerID,
			on: historyID,
			text: "Movable",
			entryTime: base
		)
		let lockedRegisterID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: lockedRegisterID,
			on: locked.id,
			text: "Secret",
			entryTime: base.addingTimeInterval(5)
		)
		let before = try #require(try store.register(id: registerID))
		let lockedBefore = try #require(
			try store.register(id: lockedRegisterID)
		)
		let service = PutIntentService(store: store, access: access)
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }

		#expect(throws: PutIntentError.registerBinInaccessible(locked.id)) {
			try service.moveRegister(
				id: registerID,
				toRegisterBin: locked.id,
				at: base.addingTimeInterval(10)
			)
		}
		#expect(throws: PutIntentError.registerNotFound(lockedRegisterID)) {
			try service.moveRegister(
				id: lockedRegisterID,
				toRegisterBin: accessible.id,
				at: base.addingTimeInterval(10)
			)
		}

		#expect(try store.register(id: registerID) == before)
		#expect(try store.register(id: lockedRegisterID) == lockedBefore)
		#expect(refreshCount == 0)
	}

	@Test func moveRegisterIntoHistoryAppliesCapacityEviction() throws {
		let store = try IntentFixtures.makeStore()
		let base = IntentFixtures.baseTime
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .orange,
			at: base
		)
		try store.setHistoryCapacity(100)
		var historyIDs: [UUID] = []
		for index in 0..<100 {
			let id = UUID()
			historyIDs.append(id)
			try IntentFixtures.saveRegister(
				in: store,
				id: id,
				on: historyID,
				text: "History \(index)",
				entryTime: base.addingTimeInterval(Double(index))
			)
		}
		let movingID = UUID()
		let captured = base.addingTimeInterval(1)
		try IntentFixtures.saveRegister(
			in: store,
			id: movingID,
			on: custom.id,
			text: "Moving",
			captureTime: captured,
			entryTime: base.addingTimeInterval(50)
		)
		let service = PutIntentService(store: store)
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }
		let moveTime = base.addingTimeInterval(500)

		let moved = try service.moveRegister(
			id: movingID,
			toRegisterBin: historyID,
			at: moveTime
		)

		#expect(moved.registerBinID == historyID)
		#expect(moved.entryTime == moveTime)
		#expect(moved.captureTime == captured)
		let history = try store.clipboardHistoryRegisters()
		#expect(history.count == 100)
		#expect(history.first?.id == movingID)
		#expect(try store.register(id: historyIDs[0]) == nil)
		#expect(try store.register(id: historyIDs[1]) != nil)
		#expect(try store.registers(onRegisterBin: custom.id).isEmpty)
		#expect(refreshCount == 1)
	}

	@Test func moveRegisterSaveFailureReturnsStorageErrorWithoutRefresh() throws
	{
		let store = try IntentFixtures.makeStore()
		let base = IntentFixtures.baseTime
		let work = try store.createRegisterBin(
			name: "Work",
			color: .purple,
			at: base
		)
		let registerID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: registerID,
			on: historyID,
			text: "Unmovable",
			entryTime: base
		)
		let before = try #require(try store.register(id: registerID))
		let service = PutIntentService(store: store)
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }
		store.injectedSaveFailure = MoveIntentTestError.saveFailed

		#expect(throws: PutIntentError.storageFailure) {
			try service.moveRegister(
				id: registerID,
				toRegisterBin: work.id,
				at: base.addingTimeInterval(100)
			)
		}

		#expect(try store.register(id: registerID) == before)
		#expect(refreshCount == 0)
	}
}
