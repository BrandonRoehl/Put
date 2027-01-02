import AppKit
import SwiftUI

/// Routes conventional vertical mouse wheels to the horizontal Register strip.
struct RegisterStripWheelMonitor: NSViewRepresentable {
	func makeNSView(context: Context) -> MonitorView { MonitorView() }

	func updateNSView(_ nsView: MonitorView, context: Context) {}

	final class MonitorView: NSView {
		private var eventMonitor: Any?

		override func hitTest(_ point: NSPoint) -> NSView? { nil }

		override func viewDidMoveToWindow() {
			super.viewDidMoveToWindow()
			removeEventMonitor()
			guard window != nil else { return }
			eventMonitor = NSEvent.addLocalMonitorForEvents(
				matching: .scrollWheel
			) {
				[weak self] event in
				guard let self, let window = self.window,
					event.window === window,
					let strip = self.enclosingScrollView,
					let content = window.contentView
				else { return event }

				let point = content.convert(event.locationInWindow, from: nil)
				return RegisterStripWheelRouting.scroll(
					strip: strip,
					hit: content.hitTest(point),
					precise: event.hasPreciseScrollingDeltas,
					deltaY: event.scrollingDeltaY
				) ? nil : event
			}
		}

		isolated deinit { removeEventMonitor() }

		private func removeEventMonitor() {
			guard let eventMonitor else { return }
			NSEvent.removeMonitor(eventMonitor)
			self.eventMonitor = nil
		}
	}
}
