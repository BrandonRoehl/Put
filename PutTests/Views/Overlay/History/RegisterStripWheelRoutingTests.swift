import AppKit
import Testing

@testable import Put

@MainActor
struct RegisterStripWheelRoutingTests {
	@Test func wheelMovesStripButPreciseEventsPassThrough() {
		let strip = NSScrollView(
			frame: NSRect(x: 0, y: 0, width: 200, height: 100)
		)
		let document = NSView(
			frame: NSRect(x: 0, y: 0, width: 800, height: 100)
		)
		strip.documentView = document

		#expect(
			RegisterStripWheelRouting.scroll(
				strip: strip,
				hit: document,
				precise: false,
				deltaY: -1
			)
		)
		#expect(strip.contentView.bounds.origin.x == 40)
		#expect(
			!RegisterStripWheelRouting.scroll(
				strip: strip,
				hit: document,
				precise: true,
				deltaY: -1
			)
		)
		#expect(strip.contentView.bounds.origin.x == 40)
	}

	@Test func nestedScrollViewKeepsWheelEvents() {
		let strip = NSScrollView(
			frame: NSRect(x: 0, y: 0, width: 200, height: 100)
		)
		let document = NSView(
			frame: NSRect(x: 0, y: 0, width: 800, height: 100)
		)
		strip.documentView = document
		let preview = NSScrollView(
			frame: NSRect(x: 0, y: 0, width: 100, height: 100)
		)
		let files = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 400))
		preview.documentView = files
		document.addSubview(preview)

		#expect(
			!RegisterStripWheelRouting.scroll(
				strip: strip,
				hit: files,
				precise: false,
				deltaY: -1
			)
		)
		#expect(strip.contentView.bounds.origin.x == 0)
	}
}
