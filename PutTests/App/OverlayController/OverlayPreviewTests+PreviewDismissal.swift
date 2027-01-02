import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayPreviewTests {
	@Test func dismissingOverlayAndSelectionChangesClosePreview() async throws {
		let store = try makeStore()
		let (overlay, _) = try await makeOverlay(store)

		overlay.togglePreview()
		#expect(overlay.isPreviewPresented)
		overlay.moveSelection(by: 1)
		#expect(!overlay.isPreviewPresented)

		overlay.togglePreview()
		#expect(overlay.isPreviewPresented)
		overlay.markDismissed()
		#expect(!overlay.isPreviewPresented)
	}

	@Test func arrowClosesPreviewThenMovesSelection() async throws {
		let store = try makeStore()
		let (overlay, _) = try await makeOverlay(store)
		let controller = makeController(store: overlay)
		let space = try keyEvent(keyCode: 49, characters: " ")
		_ = controller.handleLocalKeyDown(space)
		let selectedBefore = overlay.selectedRegisterID

		let rightArrow = try keyEvent(keyCode: 124)
		#expect(controller.handleLocalKeyDown(rightArrow) == nil)
		#expect(!overlay.isPreviewPresented)
		#expect(overlay.selectedRegisterID != selectedBefore)
	}

	@Test func returnClosesPreviewThenCommitsSelectedRegister() async throws {
		let store = try makeStore()
		var committedIDs: [UUID] = []
		let (overlay, alpha) = try await makeOverlay(store) {
			committedIDs.append($0.id)
		}
		let controller = makeController(store: overlay)
		let space = try keyEvent(keyCode: 49, characters: " ")
		_ = controller.handleLocalKeyDown(space)

		let returnKey = try keyEvent(keyCode: 36, characters: "\r")
		#expect(controller.handleLocalKeyDown(returnKey) == nil)
		await overlay.waitForPendingRegisterAction()
		#expect(!overlay.isPreviewPresented)
		#expect(committedIDs == [alpha.id])
	}

	@Test func deleteClosesPreviewThenDeletesSelectedRegister() async throws {
		let store = try makeStore()
		let (overlay, _) = try await makeOverlay(store)
		let controller = makeController(store: overlay)
		let space = try keyEvent(keyCode: 49, characters: " ")
		_ = controller.handleLocalKeyDown(space)

		let delete = try keyEvent(keyCode: 51, characters: "\u{7F}")
		#expect(controller.handleLocalKeyDown(delete) == nil)
		await overlay.loadVisibleRegistersForTesting()
		#expect(!overlay.isPreviewPresented)
		#expect(overlay.registers.count == 1)
	}

	@Test func escapeClosesPreviewBeforeLeavingOverlay() async throws {
		let store = try makeStore()
		let (overlay, _) = try await makeOverlay(store)
		let controller = makeController(store: overlay)
		let space = try keyEvent(keyCode: 49, characters: " ")
		_ = controller.handleLocalKeyDown(space)

		let escape = try keyEvent(keyCode: 53, characters: "\u{1B}")
		#expect(controller.handleLocalKeyDown(escape) == nil)
		#expect(!overlay.isPreviewPresented)
		#expect(overlay.isPresented)

		#expect(controller.handleLocalKeyDown(escape) == nil)
		#expect(!overlay.isPresented)
	}

	@Test func clickingAnotherCardClosesPreviewThenCommitsThatCard()
		async throws
	{
		let store = try makeStore()
		var committedIDs: [UUID] = []
		let (overlay, alpha) = try await makeOverlay(store) {
			committedIDs.append($0.id)
		}
		let beta = try #require(
			overlay.visibleRegisters.first(where: { $0.id != alpha.id })
		)
		let controller = makeController(store: overlay)
		controller.present()
		await overlay.loadVisibleRegistersForTesting()
		defer { controller.dismiss() }
		overlay.togglePreview()
		#expect(overlay.isPreviewPresented)

		let panelNumber = try #require(controller.panel?.windowNumber)
		controller.handleLocalMouseDown(
			windowNumber: panelNumber,
			modifierFlags: []
		)
		#expect(!overlay.isPreviewPresented)
		overlay.commit(registerID: beta.id)
		await overlay.waitForPendingRegisterAction()
		#expect(committedIDs == [beta.id])
	}
}
