import Foundation
import Testing

@testable import Put

extension CommitReorderTests {
	@Test func syncRoundTripCarriesRefreshedEntryTimeAndOrder() async throws {
		let storeA = try StorageFixtures.makeStore()
		let storeB = try StorageFixtures.makeStore()
		let oldestID = UUID()
		let newestID = UUID()
		let seeded: [(UUID, String, Double)] = [
			(oldestID, "Oldest", 0), (newestID, "Newest", 1),
		]
		for store in [storeA, storeB] {
			try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
			for (id, text, offset) in seeded {
				let time = base.addingTimeInterval(offset)
				try store.saveRegister(
					RegisterSnapshot(
						id: id,
						registerBinID: RegisterBinIdentifiers.clipboardHistory,
						kind: .text,
						text: text,
						isSyncEligible: true,
						captureTime: time,
						entryTime: time,
						updatedAt: time
					)
				)
			}
		}
		let transport = SyncTestTransport()
		let controllerA = SyncProjectionController(store: storeA) { transport }
		let controllerB = SyncProjectionController(store: storeB) { transport }
		try await controllerA.setEnabled(true)
		try await controllerB.setEnabled(true)

		let commitTime = base.addingTimeInterval(100)
		_ = try storeA.refreshEntryTime(id: oldestID, at: commitTime)
		try await controllerA.refreshFromStore()
		try await controllerB.refreshFromStore()

		let registers = try storeB.clipboardHistoryRegisters()
		#expect(registers.map(\.text) == ["Oldest", "Newest"])
		#expect(registers.first?.id == oldestID)
		#expect(registers.first?.entryTime == commitTime)
		#expect(registers.first?.updatedAt == commitTime)
		#expect(registers.first?.captureTime == base)
	}

	@Test func failedRefreshEntryTimeSaveLeavesOrderUnchanged() throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let oldest = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Oldest",
			offset: 0
		)
		let newest = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Newest",
			offset: 1
		)

		store.injectedSaveFailure = SaveError.failed
		#expect(throws: SaveError.failed) {
			try store.refreshEntryTime(
				id: oldest.id,
				at: base.addingTimeInterval(100)
			)
		}

		let registers = try store.clipboardHistoryRegisters()
		#expect(registers.map(\.id) == [newest.id, oldest.id])
		#expect(
			registers.first(where: { $0.id == oldest.id })?.entryTime
				== oldest.entryTime
		)
		#expect(
			registers.first(where: { $0.id == oldest.id })?.updatedAt
				== oldest.updatedAt
		)
	}

	@Test func failedCommitWriteLeavesOrderUnchanged() async throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let oldest = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Oldest",
			offset: 0
		)
		let newest = try seed(
			store,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Newest",
			offset: 1
		)

		let pasteboard = FakePasteboard()
		pasteboard.writeError = .representationRejected(
			PasteboardTypeName.utf8PlainText
		)
		let executor = CommitExecutor(
			pasteboard: pasteboard,
			toastPresenter: FakeToastPresenter(),
			recordOwnWrite: { _ in }
		)
		let overlayStore = OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container)
		)
		let controller = OverlayController(
			store: overlayStore,
			menuController: AppMenuController(),
			commitExecutor: executor
		)

		await controller.commit(oldest)?.value

		#expect(
			try store.clipboardHistoryRegisters().map(\.id) == [
				newest.id, oldest.id,
			]
		)
		#expect(
			try store.register(id: oldest.id)?.entryTime == oldest.entryTime
		)
	}
}
