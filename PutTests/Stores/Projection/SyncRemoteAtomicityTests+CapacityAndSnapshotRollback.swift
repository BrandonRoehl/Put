import Foundation
import Testing

@testable import Put

extension SyncRemoteAtomicityTests {
	@Test func individualRemoteCapacitySaveFailureRollsBackSettingAndEviction()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		try SyncRemoteFixtures.seedHistory(store, count: 105)
		try store.setHistoryCapacity(1_000)
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		let settingBefore = try StorageFixtures.persistedSetting(
			forKey: HistoryCapacity.settingKey,
			of: store
		)
		let updatedAtBefore = try SyncRemoteFixtures.persistedCapacityUpdatedAt(
			of: store
		)
		store.injectedSaveFailure = RemoteSaveError.failed

		#expect(throws: RemoteSaveError.failed) {
			try store.applyRemoteHistoryCapacity(
				100,
				updatedAt: base.addingTimeInterval(900)
			)
		}

		#expect(try store.historyCapacity() == 1_000)
		#expect(
			try StorageFixtures.persistedSetting(
				forKey: HistoryCapacity.settingKey,
				of: store
			) == settingBefore
		)
		#expect(
			try SyncRemoteFixtures.persistedCapacityUpdatedAt(of: store)
				== updatedAtBefore
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store) == registersBefore
		)
	}

	@Test func completeSnapshotRejectsInvalidCapacityBeforeStaging() throws {
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		let newBoard = SyncRemoteFixtures.board(name: "Never Applied")
		let newRegister = SyncRemoteFixtures.register(owner: newBoard.id)
		let snapshot = ProjectionSnapshot(
			registerBins: [newBoard],
			registers: [newRegister],
			historyCapacity: 250,
			historyCapacityUpdatedAt: base
		)

		#expect(throws: PutStoreError.invalidHistoryCapacity(250)) {
			try store.applyRemote(snapshot)
		}

		#expect(
			try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store) == registersBefore
		)
		#expect(try store.registerBin(id: newBoard.id) == nil)
		#expect(try store.register(id: newRegister.id) == nil)
	}

	@Test func completeSnapshotSaveFailureRollsBackAllStagedStages() throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let initialCustom = try store.createRegisterBin(
			name: "Existing",
			color: .blue,
			at: base
		)
		try SyncRemoteFixtures.seedHistory(store, count: 105)
		try store.setHistoryCapacity(1_000)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		let settingBefore = try StorageFixtures.persistedSetting(
			forKey: HistoryCapacity.settingKey,
			of: store
		)
		let updatedAtBefore = try SyncRemoteFixtures.persistedCapacityUpdatedAt(
			of: store
		)

		var renamed = initialCustom
		renamed.name = "Renamed Remotely"
		renamed.orderIndex = 5
		renamed.updatedAt = base.addingTimeInterval(700)
		let newBoard = SyncRemoteFixtures.board(
			name: "New Board",
			at: base.addingTimeInterval(701)
		)
		let newRegister = SyncRemoteFixtures.register(
			owner: newBoard.id,
			text: "remote new",
			at: base.addingTimeInterval(702)
		)
		let snapshot = ProjectionSnapshot(
			registerBins: [renamed, newBoard],
			registers: [newRegister],
			historyCapacity: 100,
			historyCapacityUpdatedAt: base.addingTimeInterval(800)
		)
		store.injectedSaveFailure = RemoteSaveError.failed

		#expect(throws: RemoteSaveError.failed) {
			try store.applyRemote(snapshot)
		}

		#expect(
			try StorageFixtures.persistedRegisterBins(of: store) == boardsBefore
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store) == registersBefore
		)
		#expect(
			try StorageFixtures.persistedSetting(
				forKey: HistoryCapacity.settingKey,
				of: store
			) == settingBefore
		)
		#expect(
			try SyncRemoteFixtures.persistedCapacityUpdatedAt(of: store)
				== updatedAtBefore
		)
		#expect(try store.registerBin(id: newBoard.id) == nil)
		#expect(try store.register(id: newRegister.id) == nil)
		#expect(try store.clipboardHistoryRegisters().count == 105)
		#expect(try store.historyCapacity() == 1_000)
	}
}
