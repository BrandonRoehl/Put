import AppKit

/// Shared text metrics for how many preview lines fit in the card body.
enum PreviewTextMetrics {
	static let baseFontSize: CGFloat = 12
	static let verticalPadding: CGFloat = 10

	static func lineHeight(forFontSize fontSize: CGFloat) -> CGFloat {
		let font = NSFont.systemFont(ofSize: fontSize)
		return NSLayoutManager().defaultLineHeight(for: font)
	}

	static func maxLineCount(height: CGFloat, lineHeight: CGFloat) -> Int {
		// Use the bottom padding for one more line when it fits, so text reaches the last row.
		let availableHeight = height - verticalPadding
		guard availableHeight > 0 else { return 1 }
		return max(1, Int(floor(availableHeight / lineHeight)))
	}
}
