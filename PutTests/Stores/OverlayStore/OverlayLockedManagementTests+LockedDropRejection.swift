import Foundation
import Testing

@testable import Put

extension OverlayLockedManagementTests {
	@Test
	func droppingRegistersOntoLockedTabIsRejectedWithoutMutationUntilUnlocked()
		async throws
	{
		let fixture = try seedFixture()
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: fixture.store, provider: provider)
		var notices: [ToastSpec] = []
		overlay.onNotice = { notices.append($0) }
		await overlay.presentForTesting()

		let registersBefore = try fixture.store.registers()
		let registerBinsBefore = try fixture.store.registerBins()

		#expect(
			!overlay.handleDrop(
				[.register(fixture.history1.id)],
				onto: fixture.privateBoard.id
			)
		)
		#expect(
			notices.map(\.message) == ["Unlock “Private” to move Registers."]
		)
		#expect(try fixture.store.registers() == registersBefore)
		#expect(try fixture.store.registerBins() == registerBinsBefore)
		#expect(overlay.activeRegisterBinID == historyID)

		#expect(
			!overlay.handleDrop(
				[.registers([fixture.history2.id, fixture.history1.id])],
				onto: fixture.privateBoard.id
			)
		)
		#expect(notices.count == 2)
		#expect(notices.last?.message == "Unlock “Private” to move Registers.")
		#expect(try fixture.store.registers() == registersBefore)

		// A drag payload sourced from a locked RegisterBin is also rejected
		// without mutating even when the destination is accessible.
		#expect(
			!overlay.handleDrop(
				[.register(fixture.private1.id)],
				onto: fixture.otherBoard.id
			)
		)
		#expect(
			notices.last?.message
				== RegisterBinAccessError.inaccessibleRegisterBin(
					fixture.privateBoard.id
				).message
		)
		#expect(try fixture.store.registers() == registersBefore)

		#expect(
			!overlay.handleDrop([.register(fixture.history1.id)], onto: UUID())
		)
		#expect(try fixture.store.registers() == registersBefore)

		// Tab drag-reorder stays allowed while locked because it reveals no content.
		#expect(
			overlay.handleDrop(
				[.registerBinTab(fixture.otherBoard.id)],
				onto: fixture.privateBoard.id
			)
		)
		#expect(
			overlay.registerBins.filter(\.isCustom).map(\.id) == [
				fixture.otherBoard.id, fixture.privateBoard.id,
			]
		)
		#expect(overlay.lockedRegisterBinIDs == [fixture.privateBoard.id])
		#expect(provider.requestedReasons.isEmpty)
		#expect(try fixture.store.registers() == registersBefore)

		let orderBefore = overlay.registerBins.map(\.id)
		#expect(
			!overlay.handleDrop(
				[.registerBinTab(fixture.privateBoard.id)],
				onto: historyID
			)
		)
		#expect(overlay.registerBins.map(\.id) == orderBefore)

		// After session unlock, drops onto the RegisterBin move Registers normally.
		provider.immediateOutcome = .unlocked
		overlay.selectRegisterBin(id: fixture.privateBoard.id)
		await overlay.waitForPendingUnlock()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.isRegisterBinAccessible(fixture.privateBoard.id))
		#expect(
			overlay.handleDrop(
				[.register(fixture.history1.id)],
				onto: fixture.privateBoard.id
			)
		)
		#expect(
			try fixture.store.register(id: fixture.history1.id)?.registerBinID
				== fixture.privateBoard.id
		)
		#expect(
			overlay.handleDrop(
				[.registers([fixture.history2.id, fixture.other1.id])],
				onto: fixture.privateBoard.id
			)
		)
		#expect(
			try fixture.store.register(id: fixture.history2.id)?.registerBinID
				== fixture.privateBoard.id
		)
		#expect(
			try fixture.store.register(id: fixture.other1.id)?.registerBinID
				== fixture.privateBoard.id
		)
		await overlay.loadVisibleRegistersForTesting()
	}
}
