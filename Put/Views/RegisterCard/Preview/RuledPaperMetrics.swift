import AppKit

/// Positions the rules just below the baselines of the monospaced preview text.
struct RuledPaperMetrics {
	let lineHeight: CGFloat
	let firstRuleY: CGFloat

	init(fontSize: CGFloat) {
		let font = NSFont.monospacedSystemFont(
			ofSize: fontSize,
			weight: .regular
		)
		lineHeight = NSLayoutManager().defaultLineHeight(for: font)
		let leading = (lineHeight - (font.ascender - font.descender)) / 2
		firstRuleY =
			PreviewTextMetrics.verticalPadding + font.ascender + leading + 1.5
	}

	func linePositions(height: CGFloat) -> [CGFloat] {
		var positions: [CGFloat] = []
		var y = firstRuleY
		while y < height {
			positions.append(y)
			y += lineHeight
		}
		return positions
	}
}
