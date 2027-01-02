import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayControllerKeyRoutingTests {
	@Test
	func focusedSearchPassesTextEditingKeysToFieldWithoutDeletingOrCommitting()
		async throws
	{
		let store = try makeStore()
		let alpha = try saveText("Alpha", at: 2, in: store)
		_ = try saveText("Beta", at: 1, in: store)

		var committedIDs: [UUID] = []
		let overlay = makeOverlay(store: store) { committedIDs.append($0.id) }
		await overlay.presentForTesting()
		overlay.toggleSearch()
		overlay.setSearchFieldFocused(true)
		await overlay.updateSearchForTesting("alpha")
		let controller = makeController(store: overlay)

		let registerIDs = overlay.registers.map(\.id)
		let selectedID = overlay.selectedRegisterID
		#expect(selectedID == alpha.id)

		let backspace = try keyEvent(keyCode: 51, characters: "\u{7F}")
		#expect(controller.handleLocalKeyDown(backspace) === backspace)
		#expect(overlay.registers.map(\.id) == registerIDs)
		#expect(overlay.selectedRegisterID == selectedID)

		let leftArrow = try keyEvent(keyCode: 123)
		#expect(controller.handleLocalKeyDown(leftArrow) === leftArrow)
		#expect(overlay.selectedRegisterID == selectedID)

		let returnKey = try keyEvent(keyCode: 36, characters: "\r")
		#expect(controller.handleLocalKeyDown(returnKey) === returnKey)
		#expect(committedIDs.isEmpty)

		let copy = try keyEvent(
			keyCode: UInt16(kVK_ANSI_C),
			characters: "c",
			modifiers: .command
		)
		#expect(controller.handleLocalKeyDown(copy) === copy)
		#expect(committedIDs.isEmpty)

		let characterKey = try keyEvent(keyCode: 0, characters: "a")
		#expect(controller.handleLocalKeyDown(characterKey) === characterKey)
	}

	@Test func focusedSearchKeepsSearchToggleAndQuickPasteShortcuts()
		async throws
	{
		let store = try makeStore()
		_ = try saveText("Alpha One", at: 2, in: store)
		let beta = try saveText("Beta", at: 1, in: store)

		var committedIDs: [UUID] = []
		let overlay = makeOverlay(store: store) { committedIDs.append($0.id) }
		await overlay.presentForTesting()
		overlay.toggleSearch()
		overlay.setSearchFieldFocused(true)
		await overlay.updateSearchForTesting("beta")
		let controller = makeController(store: overlay, flags: { [.command] })

		let quickPaste = try keyEvent(
			keyCode: UInt16(kVK_ANSI_1),
			characters: "1",
			modifiers: [.command]
		)
		#expect(controller.handleLocalKeyDown(quickPaste) == nil)
		await overlay.waitForPendingRegisterAction()
		await controller.waitForPendingCommit()
		#expect(committedIDs == [beta.id])

		let commandF = try keyEvent(
			keyCode: UInt16(kVK_ANSI_F),
			characters: "f",
			modifiers: [.command]
		)
		#expect(controller.handleLocalKeyDown(commandF) == nil)
		await overlay.waitForPendingSummaryLoad()
		#expect(!overlay.isSearchExpanded)
		#expect(overlay.searchQuery.isEmpty)
	}

	@Test func focusedSearchEscapeExitsSearchThenDismissesOverlay() async throws
	{
		let store = try makeStore()
		_ = try saveText("Alpha", at: 2, in: store)
		_ = try saveText("Beta", at: 1, in: store)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		overlay.setSearchFieldFocused(true)
		await overlay.updateSearchForTesting("alpha")
		let controller = makeController(store: overlay)

		let escape = try keyEvent(keyCode: 53, characters: "\u{1B}")
		#expect(controller.handleLocalKeyDown(escape) == nil)
		await overlay.waitForPendingSummaryLoad()
		#expect(!overlay.isSearchExpanded)
		#expect(overlay.searchQuery.isEmpty)
		#expect(overlay.isPresented)

		#expect(controller.handleLocalKeyDown(escape) == nil)
		#expect(!overlay.isPresented)
	}

	@Test func escapeDismissesSuggestionListBeforeSearch() async throws {
		let store = try makeStore()
		_ = try saveText("Alpha", at: 2, in: store)
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		overlay.setSearchFieldFocused(true)
		await overlay.updateSearchForTesting("a")
		overlay.setSuggestionListPresented(true)
		let controller = makeController(store: overlay)

		let token = overlay.suggestionListDismissToken
		let escape = try keyEvent(keyCode: 53, characters: "\u{1B}")
		#expect(controller.handleLocalKeyDown(escape) == nil)
		#expect(overlay.isSearchExpanded)
		#expect(overlay.suggestionListDismissToken > token)
		#expect(!overlay.isSuggestionListPresented)

		#expect(controller.handleLocalKeyDown(escape) == nil)
		await overlay.waitForPendingSummaryLoad()
		#expect(!overlay.isSearchExpanded)
	}

	@Test func escapeDismissesFilterPopoverBeforeSearch() async throws {
		let store = try makeStore()
		_ = try saveText("Alpha", at: 2, in: store)
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		overlay.setSearchFieldFocused(true)
		overlay.setFilterPopoverPresented(true)
		let controller = makeController(store: overlay)

		let token = overlay.filterPopoverDismissToken
		let escape = try keyEvent(keyCode: 53, characters: "\u{1B}")
		#expect(controller.handleLocalKeyDown(escape) == nil)
		#expect(overlay.isSearchExpanded)
		#expect(overlay.filterPopoverDismissToken > token)
		#expect(!overlay.isFilterPopoverPresented)
	}
}
