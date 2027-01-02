import AppKit
import SwiftUI

struct SearchFilterPopoverWindowReader: NSViewRepresentable {
	let onWindowNumberChange: (Int?) -> Void

	func makeNSView(context: Context) -> SearchFilterPopoverWindowView {
		let view = SearchFilterPopoverWindowView()
		view.onWindowNumberChange = onWindowNumberChange
		return view
	}

	func updateNSView(_ nsView: SearchFilterPopoverWindowView, context: Context)
	{
		nsView.onWindowNumberChange = onWindowNumberChange
	}
}

final class SearchFilterPopoverWindowView: NSView {
	var onWindowNumberChange: ((Int?) -> Void)?

	override func viewDidMoveToWindow() {
		super.viewDidMoveToWindow()
		onWindowNumberChange?(window?.windowNumber)
	}
}
