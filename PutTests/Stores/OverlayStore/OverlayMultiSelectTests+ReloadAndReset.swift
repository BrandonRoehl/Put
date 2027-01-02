import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayMultiSelectTests {
	@Test
	func reloadPreservesExistingSelectedIDsAndDoesNotAutoSelectNewCapture()
		async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C", "D"])
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()

		overlay.extendSelection(to: ids[2])
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[0], ids[1], ids[2],
			]
		)
		#expect(overlay.selectedRegisterID == ids[2])

		let newID = UUID()
		let newerTime = base.addingTimeInterval(100)
		try store.saveRegister(
			RegisterSnapshot(
				id: newID,
				registerBinID: historyID,
				kind: .text,
				text: "New capture",
				isSyncEligible: true,
				captureTime: newerTime,
				entryTime: newerTime,
				updatedAt: newerTime
			)
		)
		await overlay.reloadRegistersForTesting()
		#expect(overlay.visibleRegisters.first?.id == newID)
		#expect(overlay.selectedRegisterIDs == [ids[0], ids[1], ids[2]])
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[0], ids[1], ids[2],
			]
		)
		#expect(overlay.selectedRegisterID == ids[2])
		#expect(!overlay.isRegisterSelected(newID))

		try store.deleteRegister(id: ids[0])
		await overlay.reloadRegistersForTesting()
		#expect(overlay.selectedRegisterIDs == [ids[1], ids[2]])
		#expect(overlay.selectedRegisterID == ids[2])
		#expect(!overlay.isRegisterSelected(ids[0]))
	}

	@Test
	func
		reloadWhileFilteredReconcilesDeletedFocusToNeighborAndKeepsOtherSelected()
		async throws
	{
		let (store, ids) = try makeStore(
			texts: ["Match A", "Match B", "Match C", "Other D", "Other E"]
		)
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		await overlay.updateSearchForTesting("match")
		#expect(overlay.visibleRegisters.map(\.id) == [ids[0], ids[1], ids[2]])

		overlay.extendSelection(to: ids[2])
		#expect(overlay.selectedRegisterIDs == [ids[0], ids[1], ids[2]])
		#expect(overlay.selectedRegisterID == ids[2])

		try store.deleteRegister(id: ids[2])
		await overlay.reloadRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [ids[0], ids[1]])
		#expect(overlay.selectedRegisterIDs == [ids[0], ids[1], ids[3]])
		#expect(overlay.selectedRegisterID == ids[3])
		#expect(!overlay.isRegisterSelected(ids[2]))
	}

	@Test func searchChangesAndCollapseResetMultiSelectionToFocusedRegister()
		async throws
	{
		let (store, ids) = try makeStore(
			texts: ["Match A", "Match B", "Match C", "Other D"]
		)
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()

		overlay.extendSelection(to: ids[2])
		#expect(overlay.selectedRegisterIDs.count == 3)
		await overlay.updateSearchForTesting("match a")
		#expect(overlay.selectedRegisterIDs == [ids[0]])
		#expect(overlay.selectedRegisterID == ids[0])
		#expect(overlay.selectedRegister?.id == ids[0])

		await overlay.updateSearchForTesting("")
		#expect(overlay.selectedRegisterIDs == [ids[0]])
		#expect(overlay.selectedRegister?.id == ids[0])

		overlay.extendSelection(to: ids[1])
		#expect(overlay.selectedRegisterIDs.count == 2)
		overlay.toggleSearch()
		await overlay.collapseSearchForTesting()
		#expect(overlay.selectedRegisterIDs == [ids[1]])
		#expect(overlay.selectedRegisterID == ids[1])
	}

	@Test func dismissRegisterBinSwitchAndEmptyResultsResetSelection()
		async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C"])
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .blue,
			at: base.addingTimeInterval(50)
		)
		let customTime = base.addingTimeInterval(60)
		let customRegister = RegisterSnapshot(
			id: UUID(),
			registerBinID: custom.id,
			kind: .text,
			text: "Custom one",
			isSyncEligible: true,
			captureTime: customTime,
			entryTime: customTime,
			updatedAt: customTime
		)
		try store.saveRegister(customRegister)
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()

		overlay.extendSelection(to: ids[2])
		#expect(overlay.selectedRegisterIDs.count == 3)
		overlay.markDismissed()
		#expect(overlay.selectedRegisterIDs.isEmpty)
		#expect(overlay.selectedRegisterID == nil)

		await overlay.presentForTesting()
		overlay.extendSelection(to: ids[2])
		#expect(overlay.selectedRegisterIDs.count == 3)
		await overlay.selectRegisterBinForTesting(id: custom.id)
		#expect(overlay.selectedRegisterIDs == [customRegister.id])
		#expect(overlay.selectedRegisterID == customRegister.id)

		overlay.selectRegisterBin(id: historyID)
		await overlay.loadVisibleRegistersForTesting()
		overlay.extendSelection(to: ids[2])
		await overlay.updateSearchForTesting("missing")
		#expect(overlay.visibleRegisters.isEmpty)
		#expect(overlay.selectedRegisterIDs.isEmpty)
		#expect(overlay.selectedRegisterID == nil)
		#expect(overlay.selectedRegister == nil)
		#expect(overlay.emptyState == .noSearchResults)
	}
}
