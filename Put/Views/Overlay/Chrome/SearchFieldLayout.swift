import AppKit

struct SearchFieldLayout {
	static let fontSize: CGFloat = 13
	static let spacing: CGFloat = 5
	static let trailingPadding: CGFloat = 8
	static let clearButtonWidth: CGFloat = 18
	private static let maximumContentWidth: CGFloat = 310

	let editorWidth: CGFloat
	let chips: SearchFilterChipLayout
	let width: CGFloat

	init(text: String, chips: [SearchFilterChip]) {
		let clearWidth = text.isEmpty ? 0 : Self.clearButtonWidth + Self.spacing
		let chipSpacing = chips.isEmpty ? 0 : Self.spacing
		let fixedWidth = clearWidth + chipSpacing + Self.trailingPadding
		let minimumEditorWidth: CGFloat = chips.isEmpty ? 108 : 96
		let maximumEditorWidth =
			chips.isEmpty ? Self.maximumContentWidth - fixedWidth : 165
		let font = NSFont.systemFont(ofSize: Self.fontSize)
		let textWidth = (text as NSString).size(withAttributes: [.font: font])
			.width
		editorWidth = min(
			max(ceil(textWidth) + 10, minimumEditorWidth),
			maximumEditorWidth
		)
		self.chips = SearchFilterChipLayout(
			chips: chips,
			availableWidth: Self.maximumContentWidth - editorWidth - fixedWidth
		)
		width =
			OverlayIconButton.width + editorWidth + fixedWidth
			+ self.chips.width
	}
}
