import AppKit

enum RegisterStripWheelRouting {
	@discardableResult
	static func scroll(
		strip: NSScrollView,
		hit: NSView?,
		precise: Bool,
		deltaY: CGFloat
	) -> Bool {
		guard !precise, deltaY != 0, hit?.enclosingScrollView === strip else {
			return false
		}
		let clip = strip.contentView
		let maxX = max(
			0,
			(strip.documentView?.frame.width ?? 0) - clip.bounds.width
		)
		let x = min(max(clip.bounds.origin.x - deltaY * 40, 0), maxX)
		clip.scroll(to: NSPoint(x: x, y: clip.bounds.origin.y))
		strip.reflectScrolledClipView(clip)
		return true
	}
}
