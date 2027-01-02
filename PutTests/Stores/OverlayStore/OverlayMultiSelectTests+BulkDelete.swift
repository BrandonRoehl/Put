import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayMultiSelectTests {
	@Test
	func bulkDeleteThroughOverlayDeletesSelectionAndReconcilesNeighborFallback()
		async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.extendSelection(to: ids[2])
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[0], ids[1], ids[2],
			]
		)
		#expect(overlay.selectedRegisterID == ids[2])

		var reads: [Int] = []
		store.registerFetchObserver = { _, count in reads.append(count) }
		try overlay.deleteSelectedRegisters()
		store.registerFetchObserver = nil
		#expect(reads == [3])
		await overlay.loadVisibleRegistersForTesting()

		#expect(
			try store.clipboardHistoryRegisters().map(\.id) == [ids[3], ids[4]]
		)
		#expect(overlay.visibleRegisters.map(\.id) == [ids[3], ids[4]])
		#expect(overlay.selectedRegisterIDs == [ids[3]])
		#expect(overlay.selectedRegisterID == ids[3])

		overlay.setSelectedRegisterID(nil)
		try overlay.deleteSelectedRegisters()
		#expect(
			try store.clipboardHistoryRegisters().map(\.id) == [ids[3], ids[4]]
		)
	}

	@Test func bulkDeleteFailureRollsBackStoreAndSelectionAndRetrySucceeds()
		async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C"])
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.extendSelection(to: ids[1])
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
		#expect(overlay.selectedRegisterID == ids[1])
		let registersBefore = try store.registers()
		let persistedBefore = try StorageFixtures.persistedRegisters(of: store)
		store.injectedSaveFailure = BulkDeleteOverlaySaveError.failed

		#expect(throws: BulkDeleteOverlaySaveError.failed) {
			try overlay.deleteSelectedRegisters()
		}

		#expect(store.injectedSaveFailure == nil)
		#expect(try store.registers() == registersBefore)
		#expect(
			try StorageFixtures.persistedRegisters(of: store) == persistedBefore
		)
		#expect(overlay.visibleRegisters.map(\.id) == ids)
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
		#expect(overlay.selectedRegisterID == ids[1])

		try overlay.deleteSelectedRegisters()
		await overlay.loadVisibleRegistersForTesting()
		#expect(try store.clipboardHistoryRegisters().map(\.id) == [ids[2]])
		#expect(overlay.visibleRegisters.map(\.id) == [ids[2]])
		#expect(overlay.selectedRegisterIDs == [ids[2]])
		#expect(overlay.selectedRegisterID == ids[2])
	}

	@Test func deleteKeyDeletesWholeSelectionAndReconcilesSelection()
		async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		let controller = makeController(store: overlay)

		overlay.extendSelection(to: ids[1])
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
		let forwardDelete = try keyEvent(keyCode: 117)
		#expect(controller.handleLocalKeyDown(forwardDelete) == nil)
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			try store.clipboardHistoryRegisters().map(\.id) == [
				ids[2], ids[3], ids[4],
			]
		)
		#expect(overlay.selectedRegisterIDs == [ids[2]])
		#expect(overlay.selectedRegisterID == ids[2])

		overlay.extendSelection(to: ids[3])
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[2], ids[3]])
		let backspace = try keyEvent(keyCode: 51, characters: "\u{7F}")
		#expect(controller.handleLocalKeyDown(backspace) == nil)
		await overlay.loadVisibleRegistersForTesting()
		#expect(try store.clipboardHistoryRegisters().map(\.id) == [ids[4]])
		#expect(overlay.selectedRegisterIDs == [ids[4]])
		#expect(overlay.selectedRegisterID == ids[4])
	}

	@Test func emptyRegisterBinSelectionOperationsAreNoOps() async throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()

		#expect(overlay.selectedRegisterID == nil)
		#expect(overlay.selectedRegisterIDs.isEmpty)
		#expect(overlay.selectedRegisterIDsInVisibleOrder.isEmpty)

		overlay.selectNext()
		overlay.selectPrevious()
		overlay.extendSelection(by: 1)
		overlay.extendSelection(by: -1)
		overlay.extendSelection(to: UUID())
		overlay.toggleSelection(registerID: UUID())
		overlay.collapseSelectionToFocus()
		#expect(overlay.selectedRegisterID == nil)
		#expect(overlay.selectedRegisterIDs.isEmpty)

		await overlay.reloadRegistersForTesting()
		#expect(overlay.selectedRegisterID == nil)
		#expect(overlay.selectedRegisterIDs.isEmpty)
	}
}
