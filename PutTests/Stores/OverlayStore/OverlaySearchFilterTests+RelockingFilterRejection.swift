import Foundation
import Testing

@testable import Put

extension OverlaySearchFilterTests {
	@Test func relockingDuringInFlightFilterOnlySearchRejectsStaleResult()
		async throws
	{
		let store = try makeStore()
		let locked = try store.createRegisterBin(
			name: "Locked",
			color: .red,
			at: base
		)
		let other = try store.createRegisterBin(
			name: "Other",
			color: .blue,
			at: base
		)
		try store.setLockedRegisterBinIDs([locked.id])
		let historyID = RegisterBinIdentifiers.clipboardHistory
		let (h, otherID, secretID) = (UUID(), UUID(), UUID())
		let historySummary = RegisterSummary(
			id: h,
			registerBinID: historyID,
			entryTime: base
		)
		let otherSummary = RegisterSummary(
			id: otherID,
			registerBinID: other.id,
			entryTime: base.addingTimeInterval(10)
		)
		let secretSummary = RegisterSummary(
			id: secretID,
			registerBinID: locked.id,
			entryTime: base.addingTimeInterval(30)
		)
		let gate = RegisterGenerationGate(holding: [5])
		let loader = FakeRegisterLoader(
			active: [historySummary],
			summariesByRegisterBin: [
				historyID: [historySummary],
				other.id: [otherSummary],
				locked.id: [secretSummary],
			],
			summaryGate: gate
		)
		let provider = FakeRegisterBinUnlockProvider()
		provider.immediateOutcome = .unlocked
		let overlay = OverlayStore(
			store: store,
			loader: loader,
			unlockProvider: provider
		)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		overlay.selectRegisterBin(id: locked.id)
		await overlay.waitForPendingUnlock()
		await overlay.waitForPendingSummaryLoad()
		overlay.selectRegisterBin(id: historyID)
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.isRegisterBinSessionUnlocked(locked.id))

		overlay.toggleSearch()
		overlay.toggleSearchRegisterBin(id: other.id)
		await overlay.waitForPendingSummaryLoad()
		overlay.toggleSearchRegisterBin(id: locked.id)
		await gate.waitUntilHeld(5)

		#expect(overlay.lockRegisterBin(id: locked.id))
		await gate.waitUntilCancelled(5)
		await overlay.waitForPendingSummaryLoad()
		await gate.release(5)
		for _ in 0..<8 {
			await Task.yield()
		}

		#expect(overlay.lockedRegisterBinIDs == [locked.id])
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(
			overlay.searchableRegisterBins.map(\.id) == [historyID, other.id]
		)
		#expect(overlay.searchFilters.registerBinIDs == [historyID, other.id])
		#expect(overlay.visibleRegisterSummaries.map(\.id) == [h, otherID])
		#expect(
			!overlay.visibleRegisterSummaries.contains { $0.id == secretID }
		)
		let scopes = await loader.scopeSummaryRequests.map(\.registerBinIDs)
		#expect(
			Array(scopes.suffix(2)) == [
				[historyID, locked.id, other.id],
				[historyID, other.id],
			]
		)
		#expect(await loader.summaryCancellationStates[5] == true)
	}
}
