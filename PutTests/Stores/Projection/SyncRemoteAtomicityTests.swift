import Foundation
import Testing

@testable import Put

struct SyncRemoteAtomicityTests {
	let base = SyncRemoteFixtures.base

	@Test
	func individualRemoteRegisterBinRejectsSaveFailureWithoutPartialUpdate()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
		var updated = try #require(
			try store.registerBin(id: StorageFixtures.customBoardID)
		)
		updated.name = "Changed"
		updated.updatedAt = base.addingTimeInterval(100)
		store.injectedSaveFailure = RemoteSaveError.failed

		#expect(throws: RemoteSaveError.failed) {
			try store.applyRemoteRegisterBin(updated)
		}

		#expect(
			try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore
		)
		let previous = boardsBefore.first {
			$0.id == StorageFixtures.customBoardID
		}
		#expect(
			try store.registerBin(id: StorageFixtures.customBoardID) == previous
		)
		let newBoard = SyncRemoteFixtures.board(name: "Never Persisted")
		store.injectedSaveFailure = RemoteSaveError.failed
		#expect(throws: RemoteSaveError.failed) {
			try store.applyRemoteRegisterBin(newBoard)
		}
		#expect(try store.registerBin(id: newBoard.id) == nil)
		#expect(
			try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore
		)
	}

	@Test func individualRemoteRegisterRejectsSaveFailureWithoutPartialUpdate()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		let original = try #require(
			try store.register(id: StorageFixtures.historyRegisterID)
		)
		var updated = ProjectedRegisterSnapshot(canonical: original)
		updated.text = "changed"
		updated.entryTime = base.addingTimeInterval(100)
		updated.updatedAt = base.addingTimeInterval(100)
		store.injectedSaveFailure = RemoteSaveError.failed

		#expect(throws: RemoteSaveError.failed) {
			try store.applyRemoteRegister(updated)
		}

		#expect(
			try StorageFixtures.persistedRegisters(of: store) == registersBefore
		)
		#expect(try store.register(id: original.id) == original)
	}

	@Test func individualRemoteCapacityRejectsInvalidCapacityWithoutMutation()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)

		#expect(throws: PutStoreError.invalidHistoryCapacity(250)) {
			try store.applyRemoteHistoryCapacity(250, updatedAt: base)
		}

		#expect(try store.historyCapacity() == 100)
		#expect(
			try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store) == registersBefore
		)
	}
}
