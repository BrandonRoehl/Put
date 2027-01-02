import AppKit

struct SearchFilterChipLayout {
	static let spacing: CGFloat = 5
	static let fontSize: CGFloat = 11
	static let iconWidth: CGFloat = 12
	static let removeWidth: CGFloat = 16
	static let itemSpacing: CGFloat = 4
	static let horizontalPadding: CGFloat = 4
	private static let maximumNameWidth: CGFloat = 110

	let width: CGFloat
	let overflows: Bool
	private let measuredWidths: [CGFloat]
	private let measureName: (String) -> CGFloat

	init(
		chips: [SearchFilterChip],
		availableWidth: CGFloat,
		measureName: ((String) -> CGFloat)? = nil
	) {
		let measureName = measureName ?? Self.measure
		let fixedWidth =
			Self.iconWidth + Self.removeWidth + Self.itemSpacing * 2
			+ Self.horizontalPadding * 2
		var used: CGFloat = 0
		var widths: [CGFloat] = []
		for chip in chips {
			let nameWidth = min(
				ceil(measureName(chip.name)),
				Self.maximumNameWidth
			)
			used += (widths.isEmpty ? 0 : Self.spacing) + fixedWidth + nameWidth
			widths.append(nameWidth)
			if used > availableWidth { break }
		}
		width = min(used, availableWidth)
		overflows = used > availableWidth
		measuredWidths = widths
		self.measureName = measureName
	}

	func nameWidth(at index: Int, for chip: SearchFilterChip) -> CGFloat {
		if index < measuredWidths.count {
			return measuredWidths[index]
		}
		return min(ceil(measureName(chip.name)), Self.maximumNameWidth)
	}

	private static func measure(_ name: String) -> CGFloat {
		let font = NSFont.systemFont(ofSize: fontSize, weight: .medium)
		return (name as NSString).size(withAttributes: [.font: font]).width
	}
}
