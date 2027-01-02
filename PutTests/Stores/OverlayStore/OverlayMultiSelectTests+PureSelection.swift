import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayMultiSelectTests {
	// MARK: - Pure selection transitions

	@Test func pureSelectionMaintainsFocusAndAnchorInvariants() {
		let a = UUID()
		let b = UUID()
		let c = UUID()
		let d = UUID()
		let e = UUID()
		let visible = [a, b, c, d, e]
		var selection = RegisterSelection()

		#expect(selection.isEmpty)
		#expect(selection.focusedID == nil)
		#expect(selection.anchorID == nil)

		selection.selectOnly(b)
		#expect(selection.selectedIDs == [b])
		#expect(selection.focusedID == b)
		#expect(selection.anchorID == b)

		selection.toggle(c, visibleIDs: visible)
		#expect(selection.selectedIDs == [b, c])
		#expect(selection.focusedID == c)
		#expect(selection.anchorID == c)

		selection.toggle(b, visibleIDs: visible)
		#expect(selection.selectedIDs == [c])
		#expect(selection.focusedID == c)
		#expect(selection.anchorID == c)

		selection.toggle(c, visibleIDs: visible)
		#expect(selection.isEmpty)
		#expect(selection.focusedID == nil)
		#expect(selection.anchorID == nil)
		#expect(selection.orderedSelectedIDs(in: visible).isEmpty)
	}

	@Test func pureSelectionToggleReplacesRemovedFocusInVisibleOrder() {
		let a = UUID()
		let b = UUID()
		let c = UUID()
		let d = UUID()
		let e = UUID()
		let visible = [a, b, c, d, e]
		var selection = RegisterSelection()

		selection.selectOnly(c)
		selection.toggle(a, visibleIDs: visible)
		selection.toggle(e, visibleIDs: visible)
		selection.toggle(c, visibleIDs: visible)
		selection.toggle(c, visibleIDs: visible)
		#expect(selection.selectedIDs == [a, c, e])
		#expect(selection.focusedID == c)

		selection.toggle(c, visibleIDs: visible)
		#expect(selection.selectedIDs == [a, e])
		#expect(selection.focusedID == e)

		selection.selectOnly(c)
		selection.toggle(a, visibleIDs: visible)
		#expect(selection.focusedID == a)
		selection.toggle(a, visibleIDs: visible)
		#expect(selection.focusedID == c)
		#expect(selection.selectedIDs == [c])

		selection.toggle(c, visibleIDs: visible)
		#expect(selection.isEmpty)
		#expect(selection.focusedID == nil)
	}

	@Test
	func
		pureSelectionRangeKeepsAnchorAcrossConsecutiveShiftsAndPlainMoveCollapses()
	{
		let a = UUID()
		let b = UUID()
		let c = UUID()
		let d = UUID()
		let e = UUID()
		let visible = [a, b, c, d, e]
		var selection = RegisterSelection()

		selection.selectOnly(b)
		selection.extendRange(to: d, visibleIDs: visible)
		#expect(selection.selectedIDs == [b, c, d])
		#expect(selection.focusedID == d)
		#expect(selection.anchorID == b)
		#expect(selection.orderedSelectedIDs(in: visible) == [b, c, d])

		selection.extendRange(to: e, visibleIDs: visible)
		#expect(selection.selectedIDs == [b, c, d, e])
		#expect(selection.focusedID == e)
		#expect(selection.anchorID == b)

		selection.extendRange(to: a, visibleIDs: visible)
		#expect(selection.selectedIDs == [a, b])
		#expect(selection.focusedID == a)
		#expect(selection.anchorID == b)

		selection.extendRange(by: 1, visibleIDs: visible)
		#expect(selection.selectedIDs == [b])
		#expect(selection.focusedID == b)
		#expect(selection.anchorID == b)

		selection.extendRange(by: 2, visibleIDs: visible)
		#expect(selection.selectedIDs == [b, c, d])
		#expect(selection.focusedID == d)
		#expect(selection.anchorID == b)

		selection.moveFocus(by: 1, visibleIDs: visible)
		#expect(selection.selectedIDs == [e])
		#expect(selection.focusedID == e)
		#expect(selection.anchorID == e)

		selection.extendRange(to: c, visibleIDs: visible)
		#expect(selection.selectedIDs == [c, d, e])
		#expect(selection.focusedID == c)
		#expect(selection.anchorID == e)

		selection.collapseToFocus()
		#expect(selection.selectedIDs == [c])
		#expect(selection.focusedID == c)
		#expect(selection.anchorID == c)

		selection.extendRange(by: -1, visibleIDs: visible)
		#expect(selection.selectedIDs == [b, c])
		#expect(selection.focusedID == b)
		#expect(selection.anchorID == c)
	}
}
