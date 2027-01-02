import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayControllerKeyRoutingTests {
	@Test(arguments: [true, false])
	func commandCCopiesAndEnterDirectPastesFocusedRegister(isCopy: Bool)
		async throws
	{
		let store = try makeStore()
		let alpha = try saveText("Alpha", at: 2, in: store)
		let beta = try saveText("Beta", at: 1, in: store)
		try store.setDirectPasteEnabled(true)
		let harness = try DirectPasteHarness(store: store)
		harness.accessibility.trusted = true
		harness.previousApp.frontmost = true
		let overlay = makeOverlay(store: store)
		let controller = OverlayController(
			store: overlay,
			menuController: AppMenuController(),
			commitExecutor: harness.commitExecutor,
			directPaste: harness.coordinator,
			modifierFlagsProvider: { isCopy ? .command : [] },
			frontmostTarget: { PreviousAppTarget(harness.previousApp) }
		)
		overlay.onCommit = { [weak controller] register in
			controller?.commit(register, canCommitValidated: true)
		}
		await overlay.presentForTesting()
		overlay.extendSelectionNext()

		let event =
			try isCopy
			? keyEvent(
				keyCode: UInt16(kVK_ANSI_C),
				characters: "c",
				modifiers: .command
			)
			: keyEvent(keyCode: UInt16(kVK_Return), characters: "\r")
		#expect(controller.handleLocalKeyDown(event) == nil)
		await overlay.waitForPendingRegisterAction()
		await controller.waitForPendingCommit()

		#expect(harness.pasteboard.writtenSnapshots == [.plainText("Beta")])
		#expect(harness.accessibility.isTrustedCalls == (isCopy ? 0 : 1))
		#expect(harness.poster.postCount == (isCopy ? 0 : 1))
		#expect(!overlay.isPresented)
		#expect(
			try store.clipboardHistoryRegisters().map(\.id) == [
				beta.id, alpha.id,
			]
		)
	}

	@Test func registerShortcutsStillWorkWhenSearchFieldIsNotFocused()
		async throws
	{
		let store = try makeStore()
		let alpha = try saveText("Alpha", at: 2, in: store)
		let beta = try saveText("Beta", at: 1, in: store)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.setSearchFieldFocused(false)
		let controller = makeController(store: overlay)

		let rightArrow = try keyEvent(keyCode: 124)
		#expect(controller.handleLocalKeyDown(rightArrow) == nil)
		#expect(overlay.selectedRegisterID == beta.id)

		let backspace = try keyEvent(keyCode: 51, characters: "\u{7F}")
		#expect(controller.handleLocalKeyDown(backspace) == nil)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.registers.map(\.id) == [alpha.id])
		#expect(overlay.selectedRegisterID == alpha.id)
	}

	@Test func typingWhileSearchClosedExpandsSearchWithSeedText() async throws {
		let store = try makeStore()
		_ = try saveText("Alpha", at: 2, in: store)
		_ = try saveText("Beta", at: 1, in: store)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		#expect(!overlay.isSearchExpanded)
		let controller = makeController(store: overlay)

		let letter = try keyEvent(keyCode: 11, characters: "b")
		#expect(controller.handleLocalKeyDown(letter) == nil)
		#expect(overlay.isSearchExpanded)
		#expect(overlay.searchSeedText == "b")
		#expect(overlay.searchQuery == "b")
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.text) == ["Beta"])
	}
}
