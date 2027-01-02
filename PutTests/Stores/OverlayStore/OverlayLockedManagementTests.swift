import Foundation
import Testing

@testable import Put

struct OverlayLockedManagementTests {
	let base = CaptureTestSupport.baseTime

	let historyID = RegisterBinIdentifiers.clipboardHistory

	struct Fixture {
		let store: SwiftDataPutStore
		let privateBoard: RegisterBinSnapshot
		let otherBoard: RegisterBinSnapshot
		let history1: RegisterSnapshot
		let history2: RegisterSnapshot
		let private1: RegisterSnapshot
		let private2: RegisterSnapshot
		let other1: RegisterSnapshot
	}

	func makeStore() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		return store
	}

	func saveText(
		_ text: String,
		on boardID: UUID,
		at date: Date,
		in store: SwiftDataPutStore
	) throws -> RegisterSnapshot {
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: boardID,
			kind: .text,
			text: text,
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
		try store.saveRegister(register)
		return register
	}

	func makeOverlay(
		store: SwiftDataPutStore,
		provider: FakeRegisterBinUnlockProvider? = nil
	) -> OverlayStore {
		OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container),
			unlockProvider: provider ?? FakeRegisterBinUnlockProvider()
		)
	}

	func seedFixture() throws -> Fixture {
		let store = try makeStore()
		let privateBoard = try store.createRegisterBin(
			name: "Private",
			color: .red,
			at: base.addingTimeInterval(1)
		)
		let otherBoard = try store.createRegisterBin(
			name: "Other",
			color: .blue,
			at: base.addingTimeInterval(2)
		)
		let history1 = try saveText(
			"History 1",
			on: historyID,
			at: base.addingTimeInterval(3),
			in: store
		)
		let history2 = try saveText(
			"History 2",
			on: historyID,
			at: base.addingTimeInterval(4),
			in: store
		)
		let private1 = try saveText(
			"Secret 1",
			on: privateBoard.id,
			at: base.addingTimeInterval(5),
			in: store
		)
		let private2 = try saveText(
			"Secret 2",
			on: privateBoard.id,
			at: base.addingTimeInterval(6),
			in: store
		)
		let other1 = try saveText(
			"Other 1",
			on: otherBoard.id,
			at: base.addingTimeInterval(7),
			in: store
		)
		try store.setLockedRegisterBinIDs([privateBoard.id])
		return Fixture(
			store: store,
			privateBoard: privateBoard,
			otherBoard: otherBoard,
			history1: history1,
			history2: history2,
			private1: private1,
			private2: private2,
			other1: other1
		)
	}

	@Test
	func
		deletingSessionUnlockedRegisterBinMovesRegistersToHistoryAndRemovesLockEntry()
		async throws
	{
		let fixture = try seedFixture()
		let provider = FakeRegisterBinUnlockProvider()
		provider.immediateOutcome = .unlocked
		let overlay = makeOverlay(store: fixture.store, provider: provider)
		await overlay.presentForTesting()
		overlay.selectRegisterBin(id: fixture.privateBoard.id)
		await overlay.waitForPendingUnlock()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == fixture.privateBoard.id)
		#expect(
			overlay.sessionUnlockedRegisterBinIDs == [fixture.privateBoard.id]
		)
		let historyBefore = try fixture.store.registers(
			onRegisterBin: historyID
		)
		#expect(historyBefore.count == 2)

		try overlay.deleteRegisterBin(
			id: fixture.privateBoard.id,
			at: base.addingTimeInterval(30)
		)

		#expect(
			try fixture.store.registerBin(id: fixture.privateBoard.id) == nil
		)
		#expect(
			try fixture.store.registers(onRegisterBin: fixture.privateBoard.id)
				.isEmpty
		)
		let historyAfter = try fixture.store.registers(onRegisterBin: historyID)
		#expect(historyAfter.count == historyBefore.count + 2)
		#expect(
			Set(historyAfter.map(\.id)).isSuperset(of: [
				fixture.private1.id, fixture.private2.id,
			])
		)
		#expect(try fixture.store.lockedRegisterBinIDs().isEmpty)
		#expect(overlay.lockedRegisterBinIDs.isEmpty)
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(!overlay.isRegisterBinLocked(fixture.privateBoard.id))
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(try fixture.store.lastViewedRegisterBinID() == historyID)
		#expect(
			!overlay.registerBins.contains { $0.id == fixture.privateBoard.id }
		)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.registers.count == 4)
	}
}
