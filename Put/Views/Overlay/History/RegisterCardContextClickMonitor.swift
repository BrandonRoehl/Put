import AppKit
import SwiftUI

/// Reports right-clicks inside one Register card before SwiftUI opens its context menu
/// so selection targeting is settled before menu content is built.
struct RegisterCardContextClickMonitor: NSViewRepresentable {
	let onRightClick: () -> Void

	func makeNSView(context: Context) -> MonitorView {
		let view = MonitorView()
		view.onRightClick = onRightClick
		return view
	}

	func updateNSView(_ nsView: MonitorView, context: Context) {
		nsView.onRightClick = onRightClick
	}

	final class MonitorView: NSView {
		var onRightClick: (() -> Void)?
		private var eventMonitor: Any?

		override func hitTest(_ point: NSPoint) -> NSView? {
			nil
		}

		override func viewDidMoveToWindow() {
			super.viewDidMoveToWindow()
			removeEventMonitor()
			guard window != nil else { return }
			eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [
				.rightMouseDown
			]) {
				[weak self] event in
				guard let self, let window = self.window,
					event.window === window
				else {
					return event
				}
				let point = self.convert(event.locationInWindow, from: nil)
				if self.bounds.contains(point) {
					self.onRightClick?()
				}
				return event
			}
		}

		isolated deinit {
			removeEventMonitor()
		}

		private func removeEventMonitor() {
			guard let eventMonitor else { return }
			NSEvent.removeMonitor(eventMonitor)
			self.eventMonitor = nil
		}
	}
}
