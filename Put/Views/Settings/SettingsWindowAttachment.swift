import AppKit
import SwiftUI

/// Reports the actual SwiftUI Settings window to the presentation owner.
struct SettingsWindowAttachment: NSViewRepresentable {
	let onAttach: (NSWindow) -> Void
	let onDetach: (NSWindow) -> Void

	func makeNSView(context: Context) -> SettingsWindowAttachmentView {
		let view = SettingsWindowAttachmentView()
		view.onAttach = onAttach
		view.onDetach = onDetach
		return view
	}

	func updateNSView(_ nsView: SettingsWindowAttachmentView, context: Context)
	{
		nsView.onAttach = onAttach
		nsView.onDetach = onDetach
	}
}

final class SettingsWindowAttachmentView: NSView {
	var onAttach: ((NSWindow) -> Void)?
	var onDetach: ((NSWindow) -> Void)?
	private weak var reportedWindow: NSWindow?

	override func viewDidMoveToWindow() {
		super.viewDidMoveToWindow()
		let currentWindow = window
		guard reportedWindow !== currentWindow else { return }
		if let reportedWindow {
			onDetach?(reportedWindow)
		}
		reportedWindow = currentWindow
		if let currentWindow {
			onAttach?(currentWindow)
		}
	}
}
