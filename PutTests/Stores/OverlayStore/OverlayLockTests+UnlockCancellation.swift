import Foundation
import Testing

@testable import Put

extension OverlayLockTests {
	@Test func dismissalCancelsUnlockAndIgnoresLateSuccess() async throws {
		let seeded = try seedLockedBoard()
		let provider = FakeRegisterBinUnlockProvider()
		provider.ignoresCancellation = true
		let overlay = makeOverlay(store: seeded.store, provider: provider)
		await overlay.presentForTesting()
		overlay.selectRegisterBin(id: seeded.board.id)
		await provider.waitForRequest()

		overlay.markDismissed()
		provider.respond(.unlocked)
		await overlay.waitForPendingUnlock()

		#expect(!overlay.isPresented)
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(!overlay.isRegisterBinAccessible(seeded.board.id))
		#expect(try seeded.store.lastViewedRegisterBinID() == nil)

		await overlay.presentForTesting()
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.registers.map(\.text) == ["History one"])
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
	}

	@Test func selectingAnotherRegisterBinCancelsPendingUnlock() async throws {
		let seeded = try seedLockedBoard()
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: seeded.store, provider: provider)
		await overlay.presentForTesting()
		overlay.selectRegisterBin(id: seeded.board.id)
		await provider.waitForRequest()

		overlay.selectRegisterBin(id: seeded.otherBoard.id)
		await overlay.waitForPendingUnlock()
		await overlay.loadVisibleRegistersForTesting()

		#expect(overlay.activeRegisterBinID == seeded.otherBoard.id)
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(!overlay.isRegisterBinAccessible(seeded.board.id))
		#expect(provider.requestedReasons.count == 1)
	}

	@Test func lateUnlockSuccessAfterAnotherRegisterBinSelectedIsIgnored()
		async throws
	{
		let seeded = try seedLockedBoard()
		let provider = FakeRegisterBinUnlockProvider()
		provider.ignoresCancellation = true
		let overlay = makeOverlay(store: seeded.store, provider: provider)
		await overlay.presentForTesting()
		overlay.selectRegisterBin(id: seeded.board.id)
		await provider.waitForRequest()

		overlay.selectRegisterBin(id: seeded.otherBoard.id)
		await overlay.loadVisibleRegistersForTesting()
		provider.respond(.unlocked)
		await overlay.waitForPendingUnlock()

		#expect(overlay.activeRegisterBinID == seeded.otherBoard.id)
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(!overlay.isRegisterBinAccessible(seeded.board.id))
		#expect(
			try seeded.store.lastViewedRegisterBinID() == seeded.otherBoard.id
		)
	}

	@Test func cancellationAwareProviderCompletesWhenOverlayDismisses()
		async throws
	{
		let seeded = try seedLockedBoard()
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: seeded.store, provider: provider)
		await overlay.presentForTesting()
		overlay.selectRegisterBin(id: seeded.board.id)
		await provider.waitForRequest()

		overlay.markDismissed()
		await overlay.waitForPendingUnlock()

		#expect(!overlay.isPresented)
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(!overlay.isRegisterBinAccessible(seeded.board.id))
		#expect(overlay.activeRegisterBinID == historyID)
	}
}
