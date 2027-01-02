import Foundation
import Testing

@testable import Put

extension OverlayLockTests {
	@Test func selectingLockedTabAuthenticatesWithNameAndActivatesOnSuccess()
		async throws
	{
		let seeded = try seedLockedBoard()
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: seeded.store, provider: provider)
		await overlay.presentForTesting()
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.registers.map(\.text) == ["History one"])

		overlay.selectRegisterBin(id: seeded.board.id)
		await provider.waitForRequest()
		#expect(provider.requestedReasons.count == 1)
		#expect(provider.requestedReasons[0].contains("Private"))
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.registers.map(\.text) == ["History one"])
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)

		provider.respond(.unlocked)
		await overlay.waitForPendingUnlock()
		await overlay.loadVisibleRegistersForTesting()

		#expect(overlay.activeRegisterBinID == seeded.board.id)
		#expect(overlay.registers.map(\.text) == ["Secret one"])
		#expect(overlay.selectedRegister?.text == "Secret one")
		#expect(overlay.sessionUnlockedRegisterBinIDs == [seeded.board.id])
		#expect(try seeded.store.lastViewedRegisterBinID() == seeded.board.id)
	}

	@Test func cancelAndFailureLeavePreviousPresentationStateUnchanged()
		async throws
	{
		let seeded = try seedLockedBoard()
		let secondHistory = try saveText(
			"History two",
			on: historyID,
			at: base.addingTimeInterval(10),
			in: seeded.store
		)
		let provider = FakeRegisterBinUnlockProvider()
		var notices: [ToastSpec] = []
		let overlay = makeOverlay(store: seeded.store, provider: provider)
		overlay.onNotice = { notices.append($0) }
		await overlay.presentForTesting()
		overlay.searchQuery = "History"
		await overlay.loadVisibleRegistersForTesting()
		overlay.selectNext()
		#expect(overlay.selectedRegister?.id == seeded.historyRegister.id)

		let activeBefore = overlay.activeRegisterBinID
		let queryBefore = overlay.searchQuery
		let visibleBefore = overlay.visibleRegisterSummaries
		let selectionBefore = overlay.selectedRegisterID
		let searchTokenBefore = overlay.searchResetToken
		let scrollStartTokenBefore = overlay.scrollToStartToken

		overlay.selectRegisterBin(id: seeded.board.id)
		await provider.waitForRequest()
		provider.respond(.cancelled)
		await overlay.waitForPendingUnlock()

		#expect(overlay.activeRegisterBinID == activeBefore)
		#expect(overlay.searchQuery == queryBefore)
		#expect(overlay.visibleRegisterSummaries == visibleBefore)
		#expect(overlay.selectedRegisterID == selectionBefore)
		#expect(overlay.searchResetToken == searchTokenBefore)
		#expect(overlay.scrollToStartToken == scrollStartTokenBefore)
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(notices.isEmpty)

		overlay.selectRegisterBin(id: seeded.board.id)
		await provider.waitForRequest(count: 2)
		provider.respond(.failed("Authentication failed."))
		await overlay.waitForPendingUnlock()

		#expect(overlay.activeRegisterBinID == activeBefore)
		#expect(overlay.searchQuery == queryBefore)
		#expect(overlay.visibleRegisterSummaries == visibleBefore)
		#expect(overlay.selectedRegisterID == selectionBefore)
		#expect(overlay.searchResetToken == searchTokenBefore)
		#expect(overlay.scrollToStartToken == scrollStartTokenBefore)
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(!overlay.isRegisterBinAccessible(seeded.board.id))
		#expect(notices.map(\.message) == ["Authentication failed."])
		#expect(try seeded.store.register(id: secondHistory.id) != nil)
	}

	@Test
	func authenticationUnavailableDisablesLockAndKeepsLockedBoardsInaccessible()
		async throws
	{
		let seeded = try seedLockedBoard()
		let unlockedBoard = try seeded.store.createRegisterBin(
			name: "Unlocked",
			color: .green,
			at: base.addingTimeInterval(20)
		)
		let reason = "Touch ID is not set up on this Mac."
		let provider = FakeRegisterBinUnlockProvider()
		provider.unlockAvailability = .unavailable(reason: reason)
		var notices: [ToastSpec] = []
		let overlay = makeOverlay(store: seeded.store, provider: provider)
		overlay.onNotice = { notices.append($0) }
		await overlay.presentForTesting()

		#expect(!overlay.isRegisterBinAuthenticationAvailable)
		#expect(overlay.registerBinUnlockUnavailableReason == reason)
		#expect(!overlay.canLockRegisterBin(id: unlockedBoard.id))
		#expect(!overlay.canLockRegisterBin(id: seeded.board.id))
		#expect(!overlay.lockRegisterBin(id: unlockedBoard.id))
		#expect(!overlay.isRegisterBinLocked(unlockedBoard.id))
		#expect(
			try !seeded.store.lockedRegisterBinIDs().contains(unlockedBoard.id)
		)
		#expect(overlay.isRegisterBinAccessible(unlockedBoard.id))
		#expect(notices.map(\.message) == [reason])

		#expect(!overlay.isRegisterBinAccessible(seeded.board.id))
		#expect(
			overlay.accessibleRegisterBinIDs
				== [historyID, seeded.otherBoard.id, unlockedBoard.id]
		)
		overlay.selectRegisterBin(id: seeded.board.id)
		await overlay.waitForPendingUnlock()
		#expect(provider.requestedReasons.isEmpty)
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.registers.map(\.text) == ["History one"])
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(!overlay.isRegisterBinAccessible(seeded.board.id))
		#expect(notices.map(\.message) == [reason, reason])
		#expect(try seeded.store.lockedRegisterBinIDs() == [seeded.board.id])

		// A locked last-viewed RegisterBin also falls back to Clipboard History.
		try seeded.store.setLastViewedRegisterBinID(seeded.board.id)
		let reopened = makeOverlay(store: seeded.store, provider: provider)
		await reopened.presentForTesting()
		#expect(reopened.activeRegisterBinID == historyID)
		#expect(!reopened.isRegisterBinAccessible(seeded.board.id))
		#expect(try seeded.store.lastViewedRegisterBinID() == seeded.board.id)
	}
}
