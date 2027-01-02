import Foundation
import Testing

@testable import Put

extension OverlayLockTests {
	@Test
	func deletingRegisterBinRemovesLockEntryAndLockedManagementIsRejected()
		async throws
	{
		let seeded = try seedLockedBoard()
		let directlyDeleted = try seeded.store.createRegisterBin(
			name: "Direct",
			color: .gray,
			at: base.addingTimeInterval(30)
		)
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: seeded.store, provider: provider)
		await overlay.presentForTesting()

		// Direct store deletion removes the device-local lock entry as well.
		try seeded.store.addLockedRegisterBinID(directlyDeleted.id)
		#expect(
			try seeded.store.lockedRegisterBinIDs().contains(directlyDeleted.id)
		)
		try seeded.store.deleteCustomRegisterBin(
			id: directlyDeleted.id,
			at: base
		)
		#expect(
			try !seeded.store.lockedRegisterBinIDs().contains(
				directlyDeleted.id
			)
		)
		overlay.loadRegisterBins()

		// Locked RegisterBin management is rejected without mutation.
		let nameBefore = seeded.board.name
		let colorBefore = seeded.board.color
		overlay.beginRenamingRegisterBin(id: seeded.board.id)
		#expect(overlay.editingRegisterBinID == nil)
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				seeded.board.id
			)
		) {
			try overlay.renameRegisterBin(id: seeded.board.id, to: "Renamed")
		}
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				seeded.board.id
			)
		) {
			try overlay.recolorRegisterBin(id: seeded.board.id, color: .green)
		}
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				seeded.board.id
			)
		) {
			try overlay.deleteRegisterBin(id: seeded.board.id)
		}
		#expect(
			try seeded.store.registerBin(id: seeded.board.id)?.name
				== nameBefore
		)
		#expect(
			try seeded.store.registerBin(id: seeded.board.id)?.color
				== colorBefore
		)
		#expect(try seeded.store.lockedRegisterBinIDs() == [seeded.board.id])

		// Register moves into, out of, or targeting a locked RegisterBin are rejected.
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				seeded.board.id
			)
		) {
			try overlay.moveRegister(
				id: seeded.historyRegister.id,
				to: seeded.board.id
			)
		}
		#expect(
			try seeded.store.register(id: seeded.historyRegister.id)?
				.registerBinID == historyID
		)
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				seeded.board.id
			)
		) {
			try overlay.moveRegister(
				id: seeded.boardRegister.id,
				to: seeded.otherBoard.id
			)
		}
		#expect(
			try seeded.store.register(id: seeded.boardRegister.id)?
				.registerBinID
				== seeded.board.id
		)
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				seeded.board.id
			)
		) {
			try overlay.moveSelectedRegisters(to: seeded.board.id)
		}
		#expect(
			try seeded.store.register(id: seeded.historyRegister.id)?
				.registerBinID == historyID
		)
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				seeded.board.id
			)
		) {
			try overlay.moveRegisters(
				ids: [seeded.boardRegister.id],
				to: seeded.otherBoard.id
			)
		}
		#expect(
			try seeded.store.register(id: seeded.boardRegister.id)?
				.registerBinID
				== seeded.board.id
		)
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				seeded.board.id
			)
		) {
			try overlay.deleteRegisters(ids: [seeded.boardRegister.id])
		}
		#expect(try seeded.store.register(id: seeded.boardRegister.id) != nil)
		#expect(
			overlay.otherRegisterBins(for: seeded.historyRegister).map(\.id)
				== [seeded.otherBoard.id]
		)

		// Reordering tabs exposes no content and remains allowed while locked.
		overlay.moveRegisterBinTab(
			id: seeded.otherBoard.id,
			to: seeded.board.id
		)
		#expect(
			overlay.registerBins.filter(\.isCustom).map(\.id) == [
				seeded.otherBoard.id, seeded.board.id,
			]
		)

		// Unlocking for the session restores management and deferred deletion.
		provider.immediateOutcome = .unlocked
		overlay.selectRegisterBin(id: seeded.board.id)
		await overlay.waitForPendingUnlock()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.isRegisterBinAccessible(seeded.board.id))
		try overlay.recolorRegisterBin(id: seeded.board.id, color: .green)
		#expect(
			try seeded.store.registerBin(id: seeded.board.id)?.color == .green
		)
		try overlay.moveRegister(
			id: seeded.historyRegister.id,
			to: seeded.board.id
		)
		#expect(
			try seeded.store.register(id: seeded.historyRegister.id)?
				.registerBinID
				== seeded.board.id
		)
		try overlay.deleteRegisterBin(
			id: seeded.board.id,
			at: base.addingTimeInterval(40)
		)
		#expect(try seeded.store.registerBin(id: seeded.board.id) == nil)
		#expect(
			try !seeded.store.lockedRegisterBinIDs().contains(seeded.board.id)
		)
		#expect(!overlay.lockedRegisterBinIDs.contains(seeded.board.id))
		#expect(overlay.activeRegisterBinID == historyID)
	}
}
