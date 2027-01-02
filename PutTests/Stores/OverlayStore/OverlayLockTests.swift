import Foundation
import Testing

@testable import Put

struct OverlayLockTests {
	let base = CaptureTestSupport.baseTime

	let historyID = RegisterBinIdentifiers.clipboardHistory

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

	@MainActor

	func makeOverlay(
		store: SwiftDataPutStore,
		provider: FakeRegisterBinUnlockProvider? = nil,
		loader: (any RegisterLoading)? = nil
	) -> OverlayStore {
		OverlayStore(
			store: store,
			loader: loader
				?? SwiftDataRegisterLoader(container: store.container),
			unlockProvider: provider ?? FakeRegisterBinUnlockProvider()
		)
	}

	func seedLockedBoard(
		lockBeforePresent: Bool = true
	) throws -> (
		store: SwiftDataPutStore,
		board: RegisterBinSnapshot,
		otherBoard: RegisterBinSnapshot,
		historyRegister: RegisterSnapshot,
		boardRegister: RegisterSnapshot
	) {
		let store = try makeStore()
		let board = try store.createRegisterBin(
			name: "Private",
			color: .red,
			at: base.addingTimeInterval(1)
		)
		let otherBoard = try store.createRegisterBin(
			name: "Other",
			color: .blue,
			at: base.addingTimeInterval(2)
		)
		let historyRegister = try saveText(
			"History one",
			on: historyID,
			at: base.addingTimeInterval(3),
			in: store
		)
		let boardRegister = try saveText(
			"Secret one",
			on: board.id,
			at: base.addingTimeInterval(4),
			in: store
		)
		if lockBeforePresent {
			try store.setLockedRegisterBinIDs([board.id])
		}
		return (store, board, otherBoard, historyRegister, boardRegister)
	}

	@Test func lockPersistenceAndProjectionSnapshotsStayUnchanged() async throws
	{
		let seeded = try seedLockedBoard(lockBeforePresent: false)
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: seeded.store, provider: provider)
		await overlay.presentForTesting()

		let canonicalBefore = try seeded.store.registerBins()
		let projectionBefore = try seeded.store.projectionSnapshot()
		let projectedSchemaNames = Set(
			ProjectionSchema.schema.entities.map(\.name)
		)
		let canonicalSchemaNames = Set(
			CanonicalSchema.schema.entities.map(\.name)
		)

		#expect(overlay.lockRegisterBin(id: seeded.board.id))
		#expect(overlay.lockedRegisterBinIDs == [seeded.board.id])
		#expect(overlay.isRegisterBinLocked(seeded.board.id))
		#expect(!overlay.isRegisterBinSessionUnlocked(seeded.board.id))
		#expect(!overlay.isRegisterBinAccessible(seeded.board.id))
		#expect(overlay.isRegisterBinAccessible(seeded.otherBoard.id))
		#expect(
			overlay.accessibleRegisterBinIDs == [
				historyID, seeded.otherBoard.id,
			]
		)
		#expect(try seeded.store.lockedRegisterBinIDs() == [seeded.board.id])
		#expect(try seeded.store.registerBins() == canonicalBefore)
		#expect(try seeded.store.projectionSnapshot() == projectionBefore)
		#expect(
			canonicalSchemaNames == ["AppSetting", "RegisterBin", "Register"]
		)
		#expect(
			projectedSchemaNames == [
				"ProjectedHistoryCapacity", "ProjectedRegisterBin",
				"ProjectedRegister",
			]
		)

		// Device-local lock state persists into a fresh overlay session.
		let reopenedProvider = FakeRegisterBinUnlockProvider()
		let reopened = makeOverlay(
			store: seeded.store,
			provider: reopenedProvider
		)
		await reopened.presentForTesting()
		#expect(reopened.lockedRegisterBinIDs == [seeded.board.id])
		#expect(!reopened.isRegisterBinAccessible(seeded.board.id))
		#expect(try seeded.store.registerBins() == canonicalBefore)
		#expect(try seeded.store.projectionSnapshot() == projectionBefore)

		// Unlocking only affects the session; canonical/projection snapshots stay untouched.
		reopenedProvider.immediateOutcome = .unlocked
		reopened.selectRegisterBin(id: seeded.board.id)
		await reopened.waitForPendingUnlock()
		await reopened.loadVisibleRegistersForTesting()
		#expect(reopened.activeRegisterBinID == seeded.board.id)
		#expect(reopened.isRegisterBinSessionUnlocked(seeded.board.id))
		#expect(reopened.isRegisterBinAccessible(seeded.board.id))
		#expect(reopened.accessibleRegisterBinIDs.contains(seeded.board.id))
		#expect(try seeded.store.lockedRegisterBinIDs() == [seeded.board.id])
		#expect(try seeded.store.projectionSnapshot() == projectionBefore)
		#expect(try seeded.store.registerBins() == canonicalBefore)
	}
}
