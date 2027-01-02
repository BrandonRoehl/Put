import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayMultiSelectTests {
	// MARK: - OverlayStore selection with in-memory storage

	@Test func singleSelectionAPIsStayInSyncWithSelectedSet() async throws {
		let (store, ids) = try makeStore(texts: ["A", "B", "C"])
		let overlay = makeOverlay(store: store)

		await overlay.presentForTesting()
		#expect(overlay.selectedRegisterID == ids[0])
		#expect(overlay.selectedRegisterIDs == [ids[0]])
		#expect(overlay.isRegisterSelected(ids[0]))
		#expect(overlay.isRegisterFocused(ids[0]))
		#expect(!overlay.isRegisterSelected(ids[1]))

		overlay.selectNext()
		#expect(overlay.selectedRegisterID == ids[1])
		#expect(overlay.selectedRegisterIDs == [ids[1]])

		overlay.setSelectedRegisterID(ids[2])
		#expect(overlay.selectedRegisterID == ids[2])
		#expect(overlay.selectedRegisterIDs == [ids[2]])

		overlay.selectPrevious()
		#expect(overlay.selectedRegisterID == ids[1])
		#expect(overlay.selectedRegisterIDs == [ids[1]])
	}

	@Test func cmdToggleAddsRemovesAndMovesFocusWithoutCommitting() async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
		var committed: [UUID] = []
		let overlay = makeOverlay(store: store) { committed.append($0.id) }
		await overlay.presentForTesting()

		overlay.toggleSelection(registerID: ids[2])
		#expect(overlay.selectedRegisterIDs == [ids[0], ids[2]])
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[2]])
		#expect(overlay.selectedRegisterID == ids[2])
		#expect(!overlay.isRegisterFocused(ids[0]))

		overlay.toggleSelection(registerID: ids[4])
		#expect(overlay.selectedRegisterIDs == [ids[0], ids[2], ids[4]])
		#expect(overlay.selectedRegisterID == ids[4])

		overlay.toggleSelection(registerID: ids[4])
		#expect(overlay.selectedRegisterIDs == [ids[0], ids[2]])
		#expect(overlay.selectedRegisterID == ids[2])

		overlay.toggleSelection(registerID: ids[0])
		#expect(overlay.selectedRegisterIDs == [ids[2]])
		#expect(overlay.selectedRegisterID == ids[2])

		overlay.toggleSelection(registerID: ids[2])
		#expect(overlay.selectedRegisterIDs.isEmpty)
		#expect(overlay.selectedRegisterID == nil)
		#expect(committed.isEmpty)
	}

	@Test func toggleRemovingFocusedPicksVisibleSuccessorElsePredecessor()
		async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()

		overlay.selectNext()
		overlay.selectNext()
		overlay.toggleSelection(registerID: ids[4])
		overlay.toggleSelection(registerID: ids[0])
		overlay.toggleSelection(registerID: ids[2])
		overlay.toggleSelection(registerID: ids[2])
		#expect(overlay.selectedRegisterIDs == [ids[0], ids[2], ids[4]])
		#expect(overlay.selectedRegisterID == ids[2])

		overlay.toggleSelection(registerID: ids[2])
		#expect(overlay.selectedRegisterIDs == [ids[0], ids[4]])
		#expect(overlay.selectedRegisterID == ids[4])

		var selection = RegisterSelection()
		selection.selectOnly(ids[0])
		selection.toggle(ids[2], visibleIDs: ids)
		#expect(selection.focusedID == ids[2])
		selection.toggle(ids[2], visibleIDs: ids)
		#expect(selection.selectedRegisterIDs(orderedBy: ids) == [ids[0]])
		#expect(selection.focusedID == ids[0])
	}

	@Test
	func
		shiftClickSelectsContiguousVisibleRangeFromAnchorAndPlainArrowsCollapse()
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

		overlay.extendSelection(to: ids[4])
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[0], ids[1], ids[2], ids[3], ids[4],
			]
		)
		#expect(overlay.selectedRegisterID == ids[4])

		overlay.extendSelection(to: ids[1])
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
		#expect(overlay.selectedRegisterID == ids[1])

		overlay.selectNext()
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[2]])
		#expect(overlay.selectedRegisterID == ids[2])

		overlay.extendSelection(to: ids[4])
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[2], ids[3], ids[4],
			]
		)
		#expect(overlay.selectedRegisterID == ids[4])

		overlay.toggleSelection(registerID: ids[1])
		#expect(overlay.selectedRegisterID == ids[1])
		overlay.extendSelection(to: ids[3])
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[1], ids[2], ids[3],
			]
		)
		#expect(overlay.selectedRegisterID == ids[3])
	}

	@Test func controllerShiftArrowsExtendAndShrinkThenPlainArrowsCollapse()
		async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C", "D", "E"])
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		let controller = makeController(store: overlay)

		let shiftRight = try keyEvent(keyCode: 124, modifiers: [.shift])
		#expect(controller.handleLocalKeyDown(shiftRight) == nil)
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
		#expect(overlay.selectedRegisterID == ids[1])

		#expect(controller.handleLocalKeyDown(shiftRight) == nil)
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [
				ids[0], ids[1], ids[2],
			]
		)
		#expect(overlay.selectedRegisterID == ids[2])

		let shiftLeft = try keyEvent(keyCode: 123, modifiers: [.shift])
		#expect(controller.handleLocalKeyDown(shiftLeft) == nil)
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[0], ids[1]])
		#expect(overlay.selectedRegisterID == ids[1])

		let right = try keyEvent(keyCode: 124)
		#expect(controller.handleLocalKeyDown(right) == nil)
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[2]])
		#expect(overlay.selectedRegisterID == ids[2])

		let left = try keyEvent(keyCode: 123)
		#expect(controller.handleLocalKeyDown(left) == nil)
		#expect(overlay.selectedRegisterIDsInVisibleOrder == [ids[1]])
		#expect(overlay.selectedRegisterID == ids[1])
	}
}
