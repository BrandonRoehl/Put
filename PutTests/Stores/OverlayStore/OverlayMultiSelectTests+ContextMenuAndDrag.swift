import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayMultiSelectTests {
	@Test
	func contextMenuTargetSelectionPreservesSelectedAndSelectsOnlyUnselected()
		async throws
	{
		let a = UUID()
		let b = UUID()
		let c = UUID()
		let visible = [a, b, c]
		var selection = RegisterSelection()
		selection.selectOnly(a)
		selection.toggle(c, visibleIDs: visible)

		let preserved = RegisterCardContextMenuTarget.resolve(
			registerID: c,
			selection: selection,
			visibleIDs: visible
		)
		#expect(preserved.selection == selection)
		#expect(preserved.orderedRegisterIDs == [a, c])
		#expect(preserved.isBulk)

		let retargeted = RegisterCardContextMenuTarget.resolve(
			registerID: b,
			selection: selection,
			visibleIDs: visible
		)
		#expect(retargeted.selection.selectedIDs == [b])
		#expect(retargeted.selection.focusedID == b)
		#expect(retargeted.orderedRegisterIDs == [b])
		#expect(!retargeted.isBulk)

		let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSelection(registerID: ids[2])
		overlay.toggleSelection(registerID: ids[4])
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[0], ids[2], ids[4],
			]
		)
		#expect(overlay.selectedRegisterID == ids[4])

		let preservedInOverlay = overlay.prepareContextMenu(for: ids[2])
		#expect(preservedInOverlay.isBulk)
		#expect(
			preservedInOverlay.orderedRegisterIDs == [ids[0], ids[2], ids[4]]
		)
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[0], ids[2], ids[4],
			]
		)
		#expect(overlay.selectedRegisterID == ids[4])

		let retargetedInOverlay = overlay.prepareContextMenu(for: ids[1])
		#expect(!retargetedInOverlay.isBulk)
		#expect(retargetedInOverlay.orderedRegisterIDs == [ids[1]])
		#expect(overlay.selectedRegisterIDs == [ids[1]])
		#expect(overlay.selectedRegisterID == ids[1])
	}

	@Test func dragPayloadUsesVisibleSelectionOrderOrSingleUnselectedCard()
		async throws
	{
		let a = UUID()
		let b = UUID()
		let c = UUID()
		let d = UUID()
		#expect(
			PutDragPayload.registerDrag(
				registerID: b,
				selectedRegisterIDs: [a, b, c]
			)
				== .registers([a, b, c])
		)
		#expect(
			PutDragPayload.registerDrag(
				registerID: d,
				selectedRegisterIDs: [a, b, c]
			)
				== .register(d)
		)
		#expect(
			PutDragPayload.registerDrag(registerID: a, selectedRegisterIDs: [a])
				== .registers([a])
		)
		#expect(
			PutDragPayload.registerDrag(registerID: a, selectedRegisterIDs: [])
				== .register(a)
		)

		let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSelection(registerID: ids[4])
		overlay.toggleSelection(registerID: ids[2])
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[0], ids[2], ids[4],
			]
		)

		let selectedPayload = PutDragPayload.registerDrag(
			registerID: ids[2],
			selectedRegisterIDs: overlay.selectedRegisterIDsInVisibleOrder
		)
		#expect(selectedPayload == .registers([ids[0], ids[2], ids[4]]))

		let unselectedPayload = PutDragPayload.registerDrag(
			registerID: ids[1],
			selectedRegisterIDs: overlay.selectedRegisterIDsInVisibleOrder
		)
		#expect(unselectedPayload == .register(ids[1]))

		let draggedSelected = try #require(
			overlay.visibleRegisters.first(where: { $0.id == ids[2] })
		)
		#expect(
			overlay.dragPayload(for: draggedSelected).internalPayload
				== .registers([ids[0], ids[2], ids[4]])
		)
		let draggedUnselected = try #require(
			overlay.visibleRegisters.first(where: { $0.id == ids[1] })
		)
		#expect(
			overlay.dragPayload(for: draggedUnselected).internalPayload
				== .register(ids[1])
		)

		overlay.setSelectedRegisterID(ids[3])
		#expect(
			PutDragPayload.registerDrag(
				registerID: ids[3],
				selectedRegisterIDs: overlay.selectedRegisterIDsInVisibleOrder
			) == .registers([ids[3]])
		)
		let singleSelected = try #require(
			overlay.visibleRegisters.first(where: { $0.id == ids[3] })
		)
		#expect(
			overlay.dragPayload(for: singleSelected).internalPayload
				== .registers([ids[3]])
		)
	}
}
