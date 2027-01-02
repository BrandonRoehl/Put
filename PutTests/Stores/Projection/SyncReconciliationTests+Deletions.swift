import Foundation
import Testing

@testable import Put

extension SyncReconciliationTests {
	@Test func remoteDeletionOfCustomRegisterBinKeepsRegistersMovedByRemote()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let factory = SyncTestTransportFactory()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
		await model.setEnabled(true)
		let transport = try #require(factory.transports.first)

		let later = StorageFixtures.timestamp.addingTimeInterval(20)
		var remote = transport.remoteSnapshot
		remote.registerBins.removeAll { $0.id == StorageFixtures.customBoardID }
		remote.registers = remote.registers.map { register in
			guard register.id == StorageFixtures.customRegisterID else {
				return register
			}
			var moved = register
			moved.registerBinID = RegisterBinIdentifiers.clipboardHistory
			moved.entryTime = later
			moved.updatedAt = later
			return moved
		}
		transport.remoteSnapshot = remote
		await model.refresh()

		#expect(try store.registerBin(id: StorageFixtures.customBoardID) == nil)
		let moved = try #require(
			try store.register(id: StorageFixtures.customRegisterID)
		)
		#expect(moved.registerBinID == RegisterBinIdentifiers.clipboardHistory)
		#expect(
			try store.clipboardHistoryRegisters().contains {
				$0.id == StorageFixtures.customRegisterID
			}
		)
		#expect(
			try store.register(id: StorageFixtures.localOnlyRegisterID) != nil
		)
	}

	@Test func localDeletionIsNotResurrectedByRemoteSnapshot() async throws {
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let factory = SyncTestTransportFactory()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
		await model.setEnabled(true)
		let transport = try #require(factory.transports.first)
		#expect(
			transport.remoteSnapshot.registers.contains {
				$0.id == StorageFixtures.historyRegisterID
			}
		)

		try store.deleteRegister(id: StorageFixtures.historyRegisterID)
		await model.refresh()

		#expect(
			try store.register(id: StorageFixtures.historyRegisterID) == nil
		)
		#expect(
			!transport.remoteSnapshot.registers.contains {
				$0.id == StorageFixtures.historyRegisterID
			}
		)
		#expect(
			!(transport.uploads.last?.registers.contains {
				$0.id == StorageFixtures.historyRegisterID
			} ?? true)
		)
	}

	@Test func localDeletionAndUpdateWhileDisabledWinOverPersistedRemote()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let factory = SyncTestTransportFactory()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
		await model.setEnabled(true)
		let firstRemote = try #require(factory.transports.first).remoteSnapshot
		await model.setEnabled(false)

		try store.deleteRegister(id: StorageFixtures.historyRegisterID)
		var updated = try #require(
			try store.register(id: StorageFixtures.customRegisterID)
		)
		updated.text = "local edit while disabled"
		updated.updatedAt = StorageFixtures.timestamp.addingTimeInterval(40)
		try store.saveRegister(updated)
		factory.initialRemote = firstRemote

		await model.setEnabled(true)
		let second = try #require(factory.transports.last)
		#expect(
			try store.register(id: StorageFixtures.historyRegisterID) == nil
		)
		#expect(
			try store.register(id: StorageFixtures.customRegisterID)?.text
				== "local edit while disabled"
		)
		#expect(
			!second.remoteSnapshot.registers.contains {
				$0.id == StorageFixtures.historyRegisterID
			}
		)
		let projectedCustom = second.remoteSnapshot.registers.first {
			$0.id == StorageFixtures.customRegisterID
		}
		#expect(projectedCustom?.text == "local edit while disabled")
	}
}
