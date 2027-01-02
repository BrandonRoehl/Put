import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayMultiSelectTests {
	@Test
	func enterQuickPasteAndPlainClickCommitSingleTargetWithMultiSelection()
		async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C", "D"])
		var committed: [UUID] = []
		let overlay = makeOverlay(store: store) { committed.append($0.id) }
		await overlay.presentForTesting()
		let controller = makeController(store: overlay)

		overlay.extendSelection(to: ids[2])
		#expect(overlay.selectedRegisterIDs.count == 3)

		let enter = try keyEvent(keyCode: 36, characters: "\r")
		#expect(controller.handleLocalKeyDown(enter) == nil)
		await overlay.waitForPendingRegisterAction()
		#expect(committed == [ids[2]])

		#expect(await overlay.quickPasteLazily(slot: 1)?.id == ids[0])
		#expect(committed == [ids[2], ids[0]])

		overlay.commit(registerID: ids[1])
		await overlay.waitForPendingRegisterAction()
		#expect(committed == [ids[2], ids[0], ids[1]])

		#expect(RegisterCardTapAction.action(for: []) == .select)
		#expect(
			RegisterCardTapAction.action(for: [.command]) == .toggleSelection
		)
		#expect(RegisterCardTapAction.action(for: [.shift]) == .extendSelection)
		#expect(
			RegisterCardTapAction.action(for: [.command, .shift])
				== .toggleSelection
		)
	}

	@Test func commitDismissalClearsMultiSelectionAndLeavesFocusedTargetOnly()
		async throws
	{
		let (store, ids) = try makeStore(texts: ["A", "B", "C"])
		var committed: [UUID] = []
		let overlay = makeOverlay(store: store) { committed.append($0.id) }
		await overlay.presentForTesting()
		let controller = makeController(store: overlay)
		overlay.onCommit = { snapshot in
			committed.append(snapshot.id)
			_ = controller.commit(snapshot)
		}
		overlay.extendSelection(to: ids[2])
		#expect(overlay.selectedRegisterIDs.count == 3)

		let enter = try keyEvent(keyCode: 36, characters: "\r")
		#expect(controller.handleLocalKeyDown(enter) == nil)
		await overlay.waitForPendingRegisterAction()
		await controller.waitForPendingCommit()

		#expect(committed == [ids[2]])
		#expect(!overlay.isPresented)
		#expect(overlay.selectedRegisterIDs.isEmpty)
		#expect(overlay.selectedRegisterID == nil)
	}
}
