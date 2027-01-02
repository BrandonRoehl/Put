import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

private final class PreviewCopyTextView: NSTextView {
	var onCopy: ((String) -> Void)?

	override func copy(_ sender: Any?) {
		let selection = (string as NSString).substring(with: selectedRange())
		onCopy?(selection)
	}
}

extension OverlayPreviewTests {
	@Test func commandCCopiesPreviewSelectionAndCaptureKeepsThePreviewOpen()
		async throws
	{
		let harness = try CaptureHarness()
		var commits: [UUID] = []
		let (overlay, alpha) = try await makeOverlay(harness.store) {
			commits.append($0.id)
		}
		let controller = makeController(store: overlay)
		overlay.togglePreview()
		#expect(overlay.isPreviewPresented)

		let window = NSWindow(
			contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
			styleMask: .borderless,
			backing: .buffered,
			defer: false
		)
		let textView = PreviewCopyTextView(
			frame: window.contentView?.bounds ?? .zero
		)
		textView.isEditable = false
		textView.string = "Alpha"
		textView.onCopy = { harness.pasteboard.provide(.plainText($0)) }
		window.contentView = textView
		try #require(window.makeFirstResponder(textView))
		textView.setSelectedRange(NSRange(location: 0, length: 3))
		overlay.setPreviewPopoverWindowNumber(window.windowNumber)

		harness.clock.nowDate = base.addingTimeInterval(3)
		harness.monitor.onOutcome = { _ in
			overlay.reloadRegisters(preservingPreview: true)
		}
		let copy = try keyEvent(
			keyCode: UInt16(kVK_ANSI_C),
			characters: "c",
			modifiers: .command
		)
		#expect(controller.handleLocalKeyDown(copy) == nil)
		let outcome = await harness.monitor.pollOnce()
		await overlay.waitForPendingSummaryLoad()

		guard case .captured(let capturedID) = outcome else {
			Issue.record("Expected the preview selection to be captured")
			return
		}
		#expect(overlay.registers.first?.id == capturedID)
		#expect(overlay.registers.first?.text == "Alp")
		#expect(overlay.previewRegisterID == alpha.id)
		#expect(overlay.isPresented)
		#expect(commits.isEmpty)
	}
}
