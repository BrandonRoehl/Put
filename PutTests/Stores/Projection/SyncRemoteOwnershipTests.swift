import Foundation
import Testing

@testable import Put

struct SyncRemoteOwnershipTests {
	let base = SyncRemoteFixtures.base

	@Test func completeSnapshotAppliesRegisterBinsBeforeRegistersOwnedByThem()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let board = SyncRemoteFixtures.board(name: "Fresh Board")
		let register = SyncRemoteFixtures.register(
			owner: board.id,
			text: "owned by fresh board"
		)
		let snapshot = ProjectionSnapshot(
			registerBins: [board],
			registers: [register],
			historyCapacity: 100,
			historyCapacityUpdatedAt: base.addingTimeInterval(10)
		)

		try store.applyRemote(snapshot)

		#expect(
			try StorageFixtures.persistedRegisterBins(of: store).contains(board)
		)
		let persisted = try #require(try store.register(id: register.id))
		#expect(persisted.registerBinID == board.id)
		#expect(persisted.text == "owned by fresh board")
		#expect(try store.historyCapacity() == 100)
	}

	@Test func individualRemoteRegisterAcceptsHistoryAndCustomOwners() throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .blue,
			at: base
		)
		let historyRegister = SyncRemoteFixtures.register(
			owner: RegisterBinIdentifiers.clipboardHistory,
			text: "history"
		)
		let customRegister = SyncRemoteFixtures.register(
			owner: custom.id,
			text: "custom"
		)

		try store.applyRemoteRegister(historyRegister)
		try store.applyRemoteRegister(customRegister)

		#expect(
			try store.register(id: historyRegister.id)?.registerBinID
				== RegisterBinIdentifiers.clipboardHistory
		)
		#expect(
			try store.register(id: customRegister.id)?.registerBinID
				== custom.id
		)
		let persisted = try StorageFixtures.persistedRegisters(of: store)
		#expect(persisted.contains { $0.id == historyRegister.id })
		#expect(persisted.contains { $0.id == customRegister.id })
	}

	@Test func individualRemoteRegisterNormalizesNilOwnerOnlyWhenHistoryExists()
		throws
	{
		let store = try StorageFixtures.makeStore()
		let withoutHistory = SyncRemoteFixtures.register(
			owner: nil,
			text: "orphan"
		)

		#expect(
			throws: PutStoreError.registerBinNotFound(
				RegisterBinIdentifiers.clipboardHistory
			)
		) {
			try store.applyRemoteRegister(withoutHistory)
		}
		#expect(try StorageFixtures.persistedRegisters(of: store).isEmpty)

		let custom = try store.createRegisterBin(
			name: "Only custom",
			color: .green,
			at: base
		)
		let stillMissing = SyncRemoteFixtures.register(
			owner: nil,
			text: "still"
		)
		#expect(
			throws: PutStoreError.registerBinNotFound(
				RegisterBinIdentifiers.clipboardHistory
			)
		) {
			try store.applyRemoteRegister(stillMissing)
		}
		#expect(try store.registerBin(id: custom.id) != nil)
		#expect(try store.register(id: stillMissing.id) == nil)
		#expect(try StorageFixtures.persistedRegisters(of: store).isEmpty)

		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let normalized = SyncRemoteFixtures.register(
			owner: nil,
			text: "normalized"
		)
		try store.applyRemoteRegister(normalized)

		let saved = try #require(try store.register(id: normalized.id))
		#expect(saved.registerBinID == RegisterBinIdentifiers.clipboardHistory)
		#expect(
			try StorageFixtures.persistedRegisters(of: store).first?
				.registerBinID
				== RegisterBinIdentifiers.clipboardHistory
		)
	}
}
