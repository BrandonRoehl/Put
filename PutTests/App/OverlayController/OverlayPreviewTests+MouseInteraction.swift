import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension OverlayPreviewTests {
	private func mouseDown(at time: TimeInterval = 10) -> OverlayMouseDown {
		OverlayMouseDown(timestamp: time, location: CGPoint(x: 100, y: 100))
	}

	@Test func clickInsidePopoverKeepsOverlayAndPreviewOpen() async throws {
		let store = try makeStore()
		let (overlay, _) = try await makeOverlay(store)
		let controller = makeController(store: overlay)
		controller.present()
		await overlay.loadVisibleRegistersForTesting()
		defer { controller.dismiss() }
		overlay.togglePreview()
		#expect(overlay.isPreviewPresented)

		let popoverNumber = 424242
		overlay.setPreviewPopoverWindowNumber(popoverNumber)
		controller.handleLocalMouseDown(
			windowNumber: popoverNumber,
			modifierFlags: []
		)
		#expect(overlay.isPreviewPresented)
		#expect(controller.isOpen)
	}

	@Test func clickInsideFilterPopoverKeepsOverlayOpen() async throws {
		let store = try makeStore()
		let (overlay, _) = try await makeOverlay(store)
		let controller = makeController(store: overlay)
		controller.present()
		await overlay.loadVisibleRegistersForTesting()
		defer { controller.dismiss() }
		overlay.toggleSearch()

		let popoverNumber = 424243
		overlay.setFilterPopoverWindowNumber(popoverNumber)
		controller.handleLocalMouseDown(
			windowNumber: popoverNumber,
			modifierFlags: []
		)
		#expect(controller.isOpen)
		#expect(overlay.isSearchExpanded)

		controller.dismiss()
		overlay.setFilterPopoverWindowNumber(nil)
	}

	@Test func clickInPanelClosesPreviewAndExternalClickClosesOverlay()
		async throws
	{
		let store = try makeStore()
		let (overlay, _) = try await makeOverlay(store)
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
		#expect(controller.isOpen)

		let otherPutWindow = panelNumber + 1
		controller.handleLocalMouseDown(
			windowNumber: otherPutWindow,
			modifierFlags: []
		)
		#expect(controller.isOpen)
		controller.handleLocalMouseDown(windowNumber: nil, modifierFlags: [])
		#expect(controller.isOpen)
		controller.handleOutsideMouseDown(mouseDown(at: 10.2))
		#expect(!controller.isOpen)
	}
}
