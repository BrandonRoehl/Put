import Foundation
import Testing

@testable import Put

extension OverlayLockedManagementTests {
	@Test
	func
		programmaticMovesIntoOrOutOfInaccessibleRegisterBinAreRejectedAtomically()
		async throws
	{
		let fixture = try seedFixture()
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: fixture.store, provider: provider)
		await overlay.presentForTesting()

		let registersBefore = try fixture.store.registers()
		let registerBinsBefore = try fixture.store.registerBins()
		let lockedBefore = try fixture.store.lockedRegisterBinIDs()

		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				fixture.privateBoard.id
			)
		) {
			try overlay.moveRegister(
				id: fixture.history1.id,
				to: fixture.privateBoard.id
			)
		}
		#expect(try fixture.store.registers() == registersBefore)

		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				fixture.privateBoard.id
			)
		) {
			try overlay.moveRegister(
				id: fixture.private1.id,
				to: fixture.otherBoard.id
			)
		}
		#expect(try fixture.store.registers() == registersBefore)

		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				fixture.privateBoard.id
			)
		) {
			try overlay.moveRegisters(
				ids: [fixture.history1.id, fixture.history2.id],
				to: fixture.privateBoard.id
			)
		}
		#expect(try fixture.store.registers() == registersBefore)

		// A mixed batch rejects atomically: neither the accessible nor the
		// inaccessible source Register moves.
		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				fixture.privateBoard.id
			)
		) {
			try overlay.moveRegisters(
				ids: [fixture.other1.id, fixture.private1.id],
				to: historyID
			)
		}
		#expect(try fixture.store.registers() == registersBefore)
		#expect(
			try fixture.store.register(id: fixture.other1.id)?.registerBinID
				== fixture.otherBoard.id
		)
		#expect(
			try fixture.store.register(id: fixture.private1.id)?.registerBinID
				== fixture.privateBoard.id
		)

		#expect(
			throws: RegisterBinAccessError.inaccessibleRegisterBin(
				fixture.privateBoard.id
			)
		) {
			try overlay.deleteRegister(id: fixture.private1.id)
		}
		#expect(try fixture.store.registers() == registersBefore)
		#expect(try fixture.store.registerBins() == registerBinsBefore)
		#expect(try fixture.store.lockedRegisterBinIDs() == lockedBefore)
		#expect(overlay.lockedRegisterBinIDs == lockedBefore)

		// Move to RegisterBin destinations omit inaccessible RegisterBins.
		let history1Snapshot = try #require(
			try fixture.store.register(id: fixture.history1.id)
		)
		#expect(
			overlay.otherRegisterBins(for: history1Snapshot).map(\.id) == [
				fixture.otherBoard.id
			]
		)
		let private1Snapshot = try #require(
			try fixture.store.register(id: fixture.private1.id)
		)
		#expect(
			overlay.otherRegisterBins(for: private1Snapshot).map(\.id) == [
				historyID, fixture.otherBoard.id,
			]
		)

		// Unlock restores destinations and moves into and out of the RegisterBin.
		provider.immediateOutcome = .unlocked
		overlay.selectRegisterBin(id: fixture.privateBoard.id)
		await overlay.waitForPendingUnlock()
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.otherRegisterBins(for: history1Snapshot).map(\.id) == [
				fixture.privateBoard.id, fixture.otherBoard.id,
			]
		)
		try overlay.moveRegister(
			id: fixture.private1.id,
			to: fixture.otherBoard.id,
			at: base.addingTimeInterval(50)
		)
		#expect(
			try fixture.store.register(id: fixture.private1.id)?.registerBinID
				== fixture.otherBoard.id
		)
		try overlay.moveRegisters(
			ids: [fixture.history1.id, fixture.history2.id],
			to: fixture.privateBoard.id,
			at: base.addingTimeInterval(51)
		)
		#expect(
			try fixture.store.register(id: fixture.history1.id)?.registerBinID
				== fixture.privateBoard.id
		)
		#expect(
			try fixture.store.register(id: fixture.history2.id)?.registerBinID
				== fixture.privateBoard.id
		)
		try overlay.moveRegister(
			id: fixture.private2.id,
			to: historyID,
			at: base.addingTimeInterval(52)
		)
		#expect(
			try fixture.store.register(id: fixture.private2.id)?.registerBinID
				== historyID
		)
		await overlay.loadVisibleRegistersForTesting()
	}
}
