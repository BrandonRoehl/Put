import Foundation
import Testing

@testable import Put

extension OverlayMultiSelectTests {
	@Test func dragPayloadsShareOneOrderingProjectionAndInvalidateOnChanges()
		async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()

		overlay.toggleSelection(registerID: ids[2])
		overlay.toggleSelection(registerID: ids[4])
		let initialOrder = [ids[0], ids[2], ids[4]]
		let baselinePasses = overlay.selectionOrderingPassCount
		#expect(overlay.selectedRegisterIDsInVisibleOrder == initialOrder)
		#expect(overlay.selectionOrderingPassCount == baselinePasses + 1)
		let stablePasses = overlay.selectionOrderingPassCount

		for index in ids.indices {
			let snapshot = try #require(
				overlay.visibleRegisters.first { $0.id == ids[index] }
			)
			let expected: PutDragPayload =
				initialOrder.contains(ids[index])
				? .registers(initialOrder) : .register(ids[index])
			#expect(
				overlay.dragPayload(for: snapshot).internalPayload == expected
			)
		}
		#expect(overlay.selectedRegisterIDsInVisibleOrder.count == 3)
		#expect(overlay.selectionOrderingPassCount == stablePasses)

		overlay.visibleRegisterSummaries.reverse()
		let reversedOrder = [ids[4], ids[2], ids[0]]
		#expect(overlay.selectedRegisterIDsInVisibleOrder == reversedOrder)
		#expect(overlay.selectionOrderingPassCount == stablePasses + 1)
		let reversedPasses = overlay.selectionOrderingPassCount
		let reversedSelected = try #require(
			overlay.visibleRegisters.first { $0.id == ids[4] }
		)
		#expect(
			overlay.dragPayload(for: reversedSelected).internalPayload
				== .registers(reversedOrder)
		)
		#expect(overlay.selectionOrderingPassCount == reversedPasses)

		let replacement = RegisterSelection(
			selectedIDs: [ids[1], ids[3], ids[4]],
			focusedID: ids[4]
		)
		overlay.selection = replacement
		let replacementOrder = [ids[4], ids[3], ids[1]]
		#expect(overlay.selectedRegisterIDsInVisibleOrder == replacementOrder)
		#expect(overlay.selectionOrderingPassCount == reversedPasses + 1)
		let replacementPasses = overlay.selectionOrderingPassCount
		let replacementSelected = try #require(
			overlay.visibleRegisters.first { $0.id == ids[4] }
		)
		#expect(
			overlay.dragPayload(for: replacementSelected).internalPayload
				== .registers(replacementOrder)
		)
		let unselected = try #require(
			overlay.visibleRegisters.first { $0.id == ids[2] }
		)
		#expect(
			overlay.dragPayload(for: unselected).internalPayload
				== .register(ids[2])
		)
		#expect(overlay.selectedRegisterIDsInVisibleOrder.count == 3)
		#expect(overlay.selectionOrderingPassCount == replacementPasses)

		overlay.toggleSelection(registerID: ids[2])
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[4], ids[3], ids[2], ids[1],
			]
		)
	}

	@Test func selectionOrderingInvalidatesOnSearchAccessAndDismissal()
		async throws
	{
		let (store, ids) = try makeStore(
			texts: ["Match A", "Match B", "Other C"]
		)
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSelection(registerID: ids[1])
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
		let baseline = overlay.selectionOrderingPassCount

		await overlay.updateSearchForTesting("match")
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0]])
		#expect(overlay.selectionOrderingPassCount == baseline + 1)

		let afterSearch = overlay.selectionOrderingPassCount
		overlay.insertLockedRegisterBinID(UUID())
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0]])
		#expect(overlay.selectionOrderingPassCount == afterSearch + 1)

		let afterAccess = overlay.selectionOrderingPassCount
		overlay.markDismissed()
		#expect(overlay.visibleRegisterSummaries.isEmpty)
		#expect(overlay.selectedRegisterIDsInVisibleOrder.isEmpty)
		#expect(overlay.selectionOrderingPassCount == afterAccess + 1)
	}

	@Test func filteredDragPayloadsUseOnlyVisibleSelectionOrder()
		async throws
	{
		let (store, ids) = try makeStore(
			texts: ["Match A", "Other B", "Match C"]
		)
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		await overlay.updateSearchForTesting("match")
		#expect(overlay.visibleRegisters.map(\.id) == [ids[0], ids[2]])
		overlay.toggleSelection(registerID: ids[2])
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[2]])
		let passes = overlay.selectionOrderingPassCount

		let selected = try #require(
			overlay.visibleRegisters.first { $0.id == ids[0] }
		)
		#expect(
			overlay.dragPayload(for: selected).internalPayload
				== .registers([ids[0], ids[2]])
		)
		#expect(overlay.selectionOrderingPassCount == passes)

		overlay.setSelectedRegisterID(ids[0])
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0]])
		let unselected = try #require(
			overlay.visibleRegisters.first { $0.id == ids[2] }
		)
		#expect(
			overlay.dragPayload(for: unselected).internalPayload
				== .register(ids[2])
		)
	}
}
