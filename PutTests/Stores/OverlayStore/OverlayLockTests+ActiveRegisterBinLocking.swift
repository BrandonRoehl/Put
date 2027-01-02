import Foundation
import Testing

@testable import Put

extension OverlayLockTests {
	@Test func clipboardHistoryCannotBeLockedAndStaleUUIDsArePruned()
		async throws
	{
		let seeded = try seedLockedBoard(lockBeforePresent: false)
		let staleID = UUID()
		try seeded.store.setLockedRegisterBinIDs([
			historyID, seeded.board.id, staleID,
		])

		let overlay = makeOverlay(store: seeded.store)
		await overlay.presentForTesting()

		#expect(overlay.lockedRegisterBinIDs == [seeded.board.id])
		#expect(try seeded.store.lockedRegisterBinIDs() == [seeded.board.id])
		#expect(!overlay.isRegisterBinLocked(historyID))
		#expect(overlay.isRegisterBinAccessible(historyID))
		#expect(!overlay.canLockRegisterBin(id: historyID))
		#expect(!overlay.lockRegisterBin(id: historyID))
		#expect(!overlay.lockedRegisterBinIDs.contains(historyID))

		try seeded.store.setSetting(
			"not valid json",
			forKey: RegisterBinSettingKeys.lockedRegisterBinIDs
		)
		overlay.loadRegisterBins()
		#expect(overlay.lockedRegisterBinIDs.isEmpty)
		#expect(try seeded.store.lockedRegisterBinIDs().isEmpty)
		#expect(overlay.isRegisterBinAccessible(seeded.board.id))
	}

	@Test func lockingActiveRegisterBinRelocksAndResetsPresentationToHistory()
		async throws
	{
		let seeded = try seedLockedBoard(lockBeforePresent: false)
		let secondHistory = try saveText(
			"History newest",
			on: historyID,
			at: base.addingTimeInterval(10),
			in: seeded.store
		)
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: seeded.store, provider: provider)
		await overlay.presentForTesting()
		overlay.selectRegisterBin(id: seeded.board.id)
		await overlay.loadVisibleRegistersForTesting()
		overlay.searchQuery = "Secret"
		await overlay.loadVisibleRegistersForTesting()
		overlay.toggleSearch()
		let searchToken = overlay.searchResetToken
		let scrollToken = overlay.scrollToStartToken

		#expect(overlay.activeRegisterBinID == seeded.board.id)
		#expect(overlay.lockRegisterBin(id: seeded.board.id))

		#expect(overlay.lockedRegisterBinIDs == [seeded.board.id])
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(!overlay.isRegisterBinAccessible(seeded.board.id))
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.searchQuery.isEmpty)
		#expect(overlay.searchResetToken > searchToken)
		#expect(overlay.scrollToStartToken > scrollToken)
		#expect(overlay.loadedRegister(for: seeded.boardRegister.id) == nil)
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.registers.map(\.text) == ["History newest", "History one"]
		)
		#expect(overlay.selectedRegisterID == secondHistory.id)
		#expect(try seeded.store.lastViewedRegisterBinID() == historyID)
	}

	@Test
	func
		lockingActiveBinDiscardsItsCardsBeforeHistoryCompletesEvenWhenHistoryFails()
		async throws
	{
		let seeded = try seedLockedBoard(lockBeforePresent: false)
		let privateRegister = seeded.boardRegister
		let gate = RegisterGenerationGate(holding: [3])
		let loader = FakeRegisterLoader(
			active: [
				RegisterSummary(
					id: seeded.historyRegister.id,
					registerBinID: historyID
				)
			],
			summariesByRegisterBin: [
				seeded.board.id: [
					RegisterSummary(
						id: privateRegister.id,
						registerBinID: seeded.board.id
					)
				]
			],
			loaded: [
				privateRegister.id: RegisterCardPresentationBuilder.make(
					register: privateRegister,
					missingReferences: []
				)
			],
			summaryGate: gate,
			failingSummaries: [3]
		)
		let overlay = makeOverlay(store: seeded.store, loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		overlay.selectRegisterBin(id: seeded.board.id)
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<1)
		#expect(overlay.displayedRegister(for: privateRegister.id) != nil)
		#expect(overlay.dragPayload(forRegisterID: privateRegister.id) != nil)

		#expect(overlay.lockRegisterBin(id: seeded.board.id))
		await gate.waitUntilHeld(3)
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.visibleRegisterSummaries.isEmpty)
		#expect(overlay.displayedRegister(for: privateRegister.id) == nil)
		#expect(overlay.dragPayload(forRegisterID: privateRegister.id) == nil)
		#expect(await overlay.quickPasteLazily(slot: 1) == nil)

		await gate.release(3)
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.visibleRegisterSummaries.isEmpty)
		#expect(overlay.displayedRegister(for: privateRegister.id) == nil)
		#expect(overlay.dragPayload(forRegisterID: privateRegister.id) == nil)
	}

	@Test
	func
		activeRegisterBinLockedExternallyReloadsToHistoryWithResetPresentation()
		async throws
	{
		let seeded = try seedLockedBoard(lockBeforePresent: false)
		let overlay = makeOverlay(store: seeded.store)
		await overlay.presentForTesting()
		overlay.selectRegisterBin(id: seeded.board.id)
		await overlay.loadVisibleRegistersForTesting()
		overlay.searchQuery = "Secret"
		await overlay.loadVisibleRegistersForTesting()
		let searchToken = overlay.searchResetToken
		let scrollToken = overlay.scrollToStartToken

		try seeded.store.addLockedRegisterBinID(seeded.board.id)
		overlay.loadRegisterBins()

		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.searchQuery.isEmpty)
		#expect(overlay.searchResetToken > searchToken)
		#expect(overlay.scrollToStartToken > scrollToken)
		#expect(!overlay.isRegisterBinAccessible(seeded.board.id))
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.registers.map(\.text) == ["History one"])
	}
}
