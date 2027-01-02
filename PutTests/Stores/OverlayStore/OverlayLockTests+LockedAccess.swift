import Foundation
import Testing

@testable import Put

extension OverlayLockTests {
	@Test func inaccessibleRegistersAreNeverLoadedUntilSessionUnlock()
		async throws
	{
		let seeded = try seedLockedBoard()
		let otherID = seeded.otherBoard.id
		let hSummary = RegisterSummary(id: seeded.historyRegister.id)
		let aSummary = RegisterSummary(id: seeded.boardRegister.id)
		let oID = UUID()
		let oSummary = RegisterSummary(id: oID)
		let loaded = Dictionary(
			uniqueKeysWithValues: [
				seeded.historyRegister, seeded.boardRegister,
			].map { snapshot in
				(
					snapshot.id,
					RegisterCardPresentationBuilder.make(
						register: snapshot,
						missingReferences: []
					)
				)
			}
		)
		let loader = FakeRegisterLoader(
			active: [hSummary],
			summariesByRegisterBin: [
				historyID: [hSummary],
				seeded.board.id: [aSummary],
				otherID: [oSummary],
			],
			loaded: loaded
		)
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(
			store: seeded.store,
			provider: provider,
			loader: loader
		)
		await overlay.presentForTesting()

		#expect(
			await loader.summaryRequests.map(\.registerBinID) == [historyID]
		)
		#expect(overlay.registers.map(\.text) == ["History one"])
		#expect(
			overlay.accessibleRegisterBins.map(\.id) == [historyID, otherID]
		)

		overlay.selectRegisterBin(id: seeded.board.id)
		await provider.waitForRequest()
		#expect(
			await loader.summaryRequests.map(\.registerBinID) == [historyID]
		)
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.loadedRegister(for: seeded.boardRegister.id) == nil)
		provider.respond(.cancelled)
		await overlay.waitForPendingUnlock()
		#expect(
			await loader.summaryRequests.map(\.registerBinID) == [historyID]
		)
		#expect(overlay.registers.map(\.text) == ["History one"])

		overlay.selectRegisterBin(id: seeded.board.id)
		await provider.waitForRequest(count: 2)
		provider.respond(.unlocked)
		await overlay.waitForPendingUnlock()
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			await loader.summaryRequests.map(\.registerBinID) == [
				historyID, seeded.board.id,
			]
		)
		#expect(overlay.activeRegisterBinID == seeded.board.id)
		#expect(overlay.registers.map(\.text) == ["Secret one"])
	}

	@Test
	func lockedLastViewedFallsBackToHistoryWithoutOverwritingUntilUserChooses()
		async throws
	{
		let seeded = try seedLockedBoard()
		try seeded.store.setLastViewedRegisterBinID(seeded.board.id)
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: seeded.store, provider: provider)
		await overlay.presentForTesting()

		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.registers.map(\.text) == ["History one"])
		#expect(try seeded.store.lastViewedRegisterBinID() == seeded.board.id)
		#expect(provider.requestedReasons.isEmpty)

		// Cycling skips inaccessible RegisterBins and never prompts for them.
		overlay.showNextRegisterBin()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == seeded.otherBoard.id)
		#expect(provider.requestedReasons.isEmpty)
		#expect(
			try seeded.store.lastViewedRegisterBinID() == seeded.otherBoard.id
		)
		overlay.showNextRegisterBin()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == historyID)

		// Manual launch also preserves a locked last-viewed selection.
		try seeded.store.setLastViewedRegisterBinID(seeded.board.id)
		let manualLaunch = makeOverlay(store: seeded.store, provider: provider)
		await manualLaunch.presentForTesting(preferClipboardHistory: true)
		#expect(manualLaunch.activeRegisterBinID == historyID)
		#expect(try seeded.store.lastViewedRegisterBinID() == seeded.board.id)
	}

	@Test
	func markDismissedClearsSessionUnlocksAndRelocksAllLockedRegisterBins()
		async throws
	{
		let seeded = try seedLockedBoard()
		let provider = FakeRegisterBinUnlockProvider()
		provider.immediateOutcome = .unlocked
		let overlay = makeOverlay(store: seeded.store, provider: provider)
		await overlay.presentForTesting()
		overlay.selectRegisterBin(id: seeded.board.id)
		await overlay.waitForPendingUnlock()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == seeded.board.id)
		#expect(overlay.sessionUnlockedRegisterBinIDs == [seeded.board.id])
		#expect(try seeded.store.lastViewedRegisterBinID() == seeded.board.id)

		overlay.markDismissed()
		#expect(!overlay.isPresented)
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(!overlay.isRegisterBinAccessible(seeded.board.id))
		#expect(overlay.lockedRegisterBinIDs == [seeded.board.id])

		await overlay.presentForTesting()
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.registers.map(\.text) == ["History one"])
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(try seeded.store.lastViewedRegisterBinID() == seeded.board.id)
	}
}
