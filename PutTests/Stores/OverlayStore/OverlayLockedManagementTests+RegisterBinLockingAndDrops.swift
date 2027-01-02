import Foundation
import Testing

@testable import Put

extension OverlayLockedManagementTests {
	@Test
	func
		lockingAccessibleNonActiveRegisterBinClearsSessionUnlockAndPreservesPresentation()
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
		overlay.selectRegisterBin(id: fixture.otherBoard.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == fixture.otherBoard.id)
		#expect(
			overlay.sessionUnlockedRegisterBinIDs == [fixture.privateBoard.id]
		)
		#expect(overlay.isRegisterBinAccessible(fixture.privateBoard.id))

		overlay.beginRenamingRegisterBin(id: fixture.privateBoard.id)
		#expect(overlay.editingRegisterBinID == fixture.privateBoard.id)

		let activeBefore = overlay.activeRegisterBinID
		let queryBefore = overlay.searchQuery
		let visibleBefore = overlay.visibleRegisterSummaries
		let selectionBefore = overlay.selectedRegisterID
		let searchTokenBefore = overlay.searchResetToken
		let scrollTokenBefore = overlay.scrollToStartToken

		#expect(overlay.lockRegisterBin(id: fixture.privateBoard.id))

		#expect(overlay.lockedRegisterBinIDs == [fixture.privateBoard.id])
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(!overlay.isRegisterBinAccessible(fixture.privateBoard.id))
		#expect(overlay.editingRegisterBinID == nil)
		#expect(overlay.activeRegisterBinID == activeBefore)
		#expect(overlay.searchQuery == queryBefore)
		#expect(overlay.visibleRegisterSummaries == visibleBefore)
		#expect(overlay.selectedRegisterID == selectionBefore)
		#expect(overlay.searchResetToken == searchTokenBefore)
		#expect(overlay.scrollToStartToken == scrollTokenBefore)
		#expect(
			try fixture.store.lockedRegisterBinIDs() == [
				fixture.privateBoard.id
			]
		)
		let menu = overlay.tabMenuConfiguration(for: fixture.privateBoard)
		#expect(menu.offersUnlock)
		#expect(!menu.offersRename)
		#expect(!menu.offersChangeColor)
		#expect(!menu.offersDelete)

		// Re-locking also blocks management again.
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				fixture.privateBoard.id
			)
		) {
			try overlay.renameRegisterBin(
				id: fixture.privateBoard.id,
				to: "Blocked"
			)
		}
		#expect(
			try fixture.store.registerBin(id: fixture.privateBoard.id)?.name
				== "Private"
		)
	}

	@Test
	func droppingOntoCurrentBinPreservesRegistersAndMixedDropMovesOnlyOthers()
		async throws
	{
		let fixture = try seedFixture()
		let overlay = makeOverlay(
			store: fixture.store,
			provider: FakeRegisterBinUnlockProvider()
		)
		await overlay.presentForTesting()

		let original = try fixture.store.registers()
		#expect(
			overlay.handleDrop(
				[.register(fixture.history1.id)],
				onto: historyID
			)
		)
		#expect(
			overlay.handleDrop(
				[.registers([fixture.history2.id, fixture.history1.id])],
				onto: historyID
			)
		)
		#expect(try fixture.store.registers() == original)

		let alreadyInDestination = try #require(
			try fixture.store.register(id: fixture.history1.id)
		)
		let moving = try #require(
			try fixture.store.register(id: fixture.other1.id)
		)
		#expect(
			overlay.handleDrop(
				[.registers([fixture.history1.id, fixture.other1.id])],
				onto: historyID
			)
		)
		#expect(
			try fixture.store.register(id: fixture.history1.id)
				== alreadyInDestination
		)
		let moved = try #require(
			try fixture.store.register(id: fixture.other1.id)
		)
		#expect(moved.registerBinID == historyID)
		#expect(moved.captureTime == moving.captureTime)
		await overlay.loadVisibleRegistersForTesting()
	}
}
