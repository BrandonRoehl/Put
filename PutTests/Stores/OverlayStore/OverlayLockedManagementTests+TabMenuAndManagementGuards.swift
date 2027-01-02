import Foundation
import Testing

@testable import Put

extension OverlayLockedManagementTests {
	@Test
	func inaccessibleTabMenuOffersOnlyUnlockAndAccessibleOffersManagement()
		async throws
	{
		let fixture = try seedFixture()
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: fixture.store, provider: provider)
		await overlay.presentForTesting()

		let lockedMenu = overlay.tabMenuConfiguration(for: fixture.privateBoard)
		#expect(
			lockedMenu
				== RegisterBinTabMenuConfiguration(
					offersUnlock: true,
					isUnlockEnabled: true,
					unavailableReason: nil
				)
		)
		#expect(!lockedMenu.offersRename)
		#expect(!lockedMenu.offersChangeColor)
		#expect(!lockedMenu.offersLock)
		#expect(!lockedMenu.offersDelete)

		let accessibleMenu = overlay.tabMenuConfiguration(
			for: fixture.otherBoard
		)
		#expect(
			accessibleMenu
				== RegisterBinTabMenuConfiguration(
					offersRename: true,
					offersChangeColor: true,
					offersLock: true,
					offersDelete: true,
					isLockEnabled: true,
					unavailableReason: nil
				)
		)
		#expect(!accessibleMenu.offersUnlock)

		let historyMenu = overlay.tabMenuConfiguration(for: .clipboardHistory())
		#expect(
			historyMenu == RegisterBinTabMenuConfiguration(offersRename: true)
		)

		// Authentication unavailable disables Unlock/Lock with an explanation
		// but never exposes management actions for an inaccessible RegisterBin.
		let reason = "Touch ID is not set up on this Mac."
		provider.unlockAvailability = .unavailable(reason: reason)
		let unavailableLocked = overlay.tabMenuConfiguration(
			for: fixture.privateBoard
		)
		#expect(unavailableLocked.offersUnlock)
		#expect(!unavailableLocked.isUnlockEnabled)
		#expect(unavailableLocked.unavailableReason == reason)
		#expect(!unavailableLocked.offersRename)
		#expect(!unavailableLocked.offersChangeColor)
		#expect(!unavailableLocked.offersLock)
		#expect(!unavailableLocked.offersDelete)
		let unavailableAccessible = overlay.tabMenuConfiguration(
			for: fixture.otherBoard
		)
		#expect(unavailableAccessible.offersLock)
		#expect(!unavailableAccessible.isLockEnabled)
		#expect(unavailableAccessible.unavailableReason == reason)
		#expect(unavailableAccessible.offersRename)
		#expect(unavailableAccessible.offersChangeColor)
		#expect(unavailableAccessible.offersDelete)

		// Session unlock restores normal management actions and Lock RegisterBin.
		provider.unlockAvailability = .available
		provider.immediateOutcome = .unlocked
		overlay.selectRegisterBin(id: fixture.privateBoard.id)
		await overlay.waitForPendingUnlock()
		await overlay.loadVisibleRegistersForTesting()
		let unlockedMenu = overlay.tabMenuConfiguration(
			for: fixture.privateBoard
		)
		#expect(unlockedMenu.offersRename)
		#expect(unlockedMenu.offersChangeColor)
		#expect(unlockedMenu.offersLock)
		#expect(unlockedMenu.isLockEnabled)
		#expect(unlockedMenu.offersDelete)
		#expect(!unlockedMenu.offersUnlock)
	}

	@Test
	func lockedRegisterBinManagementIsRejectedWithoutMutationUntilUnlocked()
		async throws
	{
		let fixture = try seedFixture()
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: fixture.store, provider: provider)
		await overlay.presentForTesting()

		let boardBefore = try #require(
			try fixture.store.registerBin(id: fixture.privateBoard.id)
		)
		let registersBefore = try fixture.store.registers()
		let lockedBefore = try fixture.store.lockedRegisterBinIDs()
		let registerBinsBefore = try fixture.store.registerBins()

		overlay.beginRenamingRegisterBin(id: fixture.privateBoard.id)
		#expect(overlay.editingRegisterBinID == nil)
		overlay.commitRename(of: fixture.privateBoard.id, to: "Hacked")
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				fixture.privateBoard.id
			)
		) {
			try overlay.renameRegisterBin(
				id: fixture.privateBoard.id,
				to: "Renamed"
			)
		}
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				fixture.privateBoard.id
			)
		) {
			try overlay.recolorRegisterBin(
				id: fixture.privateBoard.id,
				color: .green
			)
		}
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				fixture.privateBoard.id
			)
		) {
			try overlay.deleteRegisterBin(id: fixture.privateBoard.id)
		}
		#expect(
			try fixture.store.registerBin(id: fixture.privateBoard.id)
				== boardBefore
		)
		#expect(try fixture.store.registers() == registersBefore)
		#expect(try fixture.store.lockedRegisterBinIDs() == lockedBefore)
		#expect(try fixture.store.registerBins() == registerBinsBefore)
		#expect(overlay.lockedRegisterBinIDs == lockedBefore)
		#expect(overlay.editingRegisterBinID == nil)
		#expect(overlay.activeRegisterBinID == historyID)

		provider.immediateOutcome = .unlocked
		overlay.selectRegisterBin(id: fixture.privateBoard.id)
		await overlay.waitForPendingUnlock()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.isRegisterBinAccessible(fixture.privateBoard.id))
		#expect(overlay.activeRegisterBinID == fixture.privateBoard.id)

		overlay.beginRenamingRegisterBin(id: fixture.privateBoard.id)
		#expect(overlay.editingRegisterBinID == fixture.privateBoard.id)
		overlay.commitRename(
			of: fixture.privateBoard.id,
			to: "Renamed",
			at: base.addingTimeInterval(20)
		)
		#expect(overlay.editingRegisterBinID == nil)
		#expect(
			try fixture.store.registerBin(id: fixture.privateBoard.id)?.name
				== "Renamed"
		)
		try overlay.renameRegisterBin(
			id: fixture.privateBoard.id,
			to: "Renamed Twice",
			at: base.addingTimeInterval(21)
		)
		#expect(
			try fixture.store.registerBin(id: fixture.privateBoard.id)?.name
				== "Renamed Twice"
		)
		try overlay.recolorRegisterBin(
			id: fixture.privateBoard.id,
			color: .green,
			at: base.addingTimeInterval(22)
		)
		#expect(
			try fixture.store.registerBin(id: fixture.privateBoard.id)?.color
				== .green
		)
		#expect(
			try fixture.store.lockedRegisterBinIDs() == [
				fixture.privateBoard.id
			]
		)
		#expect(try fixture.store.registers() == registersBefore)
	}
}
