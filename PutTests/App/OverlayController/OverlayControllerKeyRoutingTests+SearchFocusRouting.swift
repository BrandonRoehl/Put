import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayControllerKeyRoutingTests {
	@Test func unfocusedExpandedSearchCmdFFocusesWithoutClearingQuery()
		async throws
	{
		let store = try makeStore()
		_ = try saveText("Alpha", at: 2, in: store)
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		overlay.setSearchFieldFocused(false)
		await overlay.updateSearchForTesting("alpha")
		let controller = makeController(store: overlay)

		let focusToken = overlay.searchFocusToken
		let commandF = try keyEvent(
			keyCode: UInt16(kVK_ANSI_F),
			characters: "f",
			modifiers: [.command]
		)
		#expect(controller.handleLocalKeyDown(commandF) == nil)
		#expect(overlay.isSearchExpanded)
		#expect(overlay.searchQuery == "alpha")
		#expect(overlay.searchFocusToken > focusToken)
	}

	@Test func typingWhileExpandedSearchIsUnfocusedFocusesAndQueuesText()
		async throws
	{
		let store = try makeStore()
		_ = try saveText("Alpha", at: 2, in: store)
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		overlay.setSearchFieldFocused(false)
		await overlay.updateSearchForTesting("alpha")
		let controller = makeController(store: overlay)

		let focusToken = overlay.searchFocusToken
		let typedToken = overlay.searchTypedTextToken
		let characterKey = try keyEvent(keyCode: 0, characters: "x")
		#expect(controller.handleLocalKeyDown(characterKey) == nil)
		#expect(overlay.isSearchExpanded)
		#expect(overlay.searchQuery == "alpha")
		#expect(overlay.searchFocusToken > focusToken)
		#expect(overlay.searchTypedTextToken > typedToken)
		#expect(overlay.takePendingSearchTypedText() == "x")
		#expect(overlay.takePendingSearchTypedText().isEmpty)
	}

	@Test func expandingSearchImmediatelyRoutesEditingKeysToField() async throws
	{
		let store = try makeStore()
		_ = try saveText("Alpha", at: 2, in: store)
		_ = try saveText("Beta", at: 1, in: store)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		#expect(overlay.isSearchFieldFocused)
		let controller = makeController(store: overlay)

		let backspace = try keyEvent(keyCode: 51, characters: "\u{7F}")
		#expect(controller.handleLocalKeyDown(backspace) === backspace)
		#expect(overlay.registers.count == 2)
	}

	@Test func focusedSearchKeepsShiftedDigitsForTheField() async throws {
		let store = try makeStore()
		let alpha = try saveText("Alpha", at: 2, in: store)
		_ = try saveText("Beta", at: 1, in: store)

		var committedIDs: [UUID] = []
		let overlay = makeOverlay(store: store) { committedIDs.append($0.id) }
		await overlay.presentForTesting()
		overlay.toggleSearch()
		let controller = makeController(
			store: overlay,
			flags: { [.shift] },
			plainTextModifier: .command,
			quickPasteModifier: .shift
		)

		let shiftedDigit = try keyEvent(
			keyCode: UInt16(kVK_ANSI_1),
			characters: "!",
			modifiers: [.shift]
		)
		#expect(controller.handleLocalKeyDown(shiftedDigit) === shiftedDigit)
		#expect(committedIDs.isEmpty)

		overlay.collapseSearch()
		#expect(controller.handleLocalKeyDown(shiftedDigit) == nil)
		await overlay.waitForPendingRegisterAction()
		await controller.waitForPendingCommit()
		#expect(committedIDs == [alpha.id])
	}
}
