import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayPreviewTests {
	@Test func holdingSpaceRepeatDoesNotTogglePreview() async throws {
		let store = try makeStore()
		let (overlay, _) = try await makeOverlay(store)
		let controller = makeController(store: overlay)

		let space = try keyEvent(keyCode: 49, characters: " ")
		_ = controller.handleLocalKeyDown(space)
		#expect(overlay.isPreviewPresented)

		let repeatSpace = try keyEvent(
			keyCode: 49,
			characters: " ",
			isARepeat: true
		)
		#expect(controller.handleLocalKeyDown(repeatSpace) == nil)
		#expect(overlay.isPreviewPresented)

		#expect(controller.handleLocalKeyDown(repeatSpace) == nil)
		#expect(overlay.isPreviewPresented)

		let keyUpSpace = try keyEvent(keyCode: 49, characters: " ")
		_ = controller.handleLocalKeyDown(keyUpSpace)
		#expect(!overlay.isPreviewPresented)
	}

	@Test func registerBinRenameFieldReceivesSpaceAsText() async throws {
		let store = try makeStore()
		let (overlay, _) = try await makeOverlay(store)
		overlay.setEditingRegisterBinID(UUID())
		let controller = makeController(store: overlay)

		let space = try keyEvent(keyCode: 49, characters: " ")
		#expect(controller.handleLocalKeyDown(space) === space)
		#expect(!overlay.isPreviewPresented)
	}
}
