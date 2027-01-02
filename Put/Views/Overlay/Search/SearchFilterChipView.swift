import SwiftUI

/// Capsule chip shown inside the Search field for one active filter.
struct SearchFilterChipView: View {
	let chip: SearchFilterChip
	let nameWidth: CGFloat
	let store: OverlayStore
	let onRemove: () -> Void

	@State private var isRemoveHovered = false
	@Environment(\.accessibilityReduceMotion) private var reduceMotion

	var body: some View {
		HStack(spacing: SearchFilterChipLayout.itemSpacing) {
			icon
				.frame(width: SearchFilterChipLayout.iconWidth, height: 12)
				.accessibilityHidden(true)
			Text(chip.name)
				.font(
					.system(
						size: SearchFilterChipLayout.fontSize,
						weight: .medium
					)
				)
				.foregroundStyle(.primary)
				.lineLimit(1)
				.truncationMode(.tail)
				.frame(width: nameWidth, alignment: .leading)
			Button(action: onRemove) {
				Image(systemName: "xmark")
					.font(.system(size: 8, weight: .bold))
					.foregroundStyle(isRemoveHovered ? .primary : .secondary)
					.frame(
						width: SearchFilterChipLayout.removeWidth,
						height: 16
					)
					.background(
						Color.primary.opacity(isRemoveHovered ? 0.12 : 0),
						in: Circle()
					)
					.contentShape(Circle())
			}
			.buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
			.onHover { hovering in
				isRemoveHovered = hovering
			}
			.animation(
				reduceMotion ? nil : .easeOut(duration: 0.1),
				value: isRemoveHovered
			)
			.accessibilityLabel("Remove filter")
			.accessibilityValue(chip.name)
			.help("Remove \(chip.name) filter")
		}
		.padding(.horizontal, SearchFilterChipLayout.horizontalPadding)
		.padding(.vertical, 2)
		.background(Color.accentColor.opacity(0.22), in: Capsule())
		.accessibilityElement(children: .contain)
	}

	@ViewBuilder private var icon: some View {
		switch chip.value {
		case .app(let id):
			Image(
				nsImage: SourceAppIconResolver.icon(
					forBundleID: id.bundleIdentifier
				)
			)
			.resizable()
			.interpolation(.high)
		case .kind(let kind):
			Image(systemName: kind.filterSymbolName)
				.font(.system(size: 10, weight: .semibold))
				.foregroundStyle(.primary)
		case .bin(let id):
			Circle()
				.fill(binColor(id))
				.frame(width: 8, height: 8)
		}
	}

	private func binColor(_ id: UUID) -> Color {
		guard
			let board = store.searchableRegisterBins.first(where: {
				$0.id == id
			})
		else {
			return .gray
		}
		return board.isClipboardHistory
			? RegisterBinPalette.clipboardHistoryColor
			: board.color.color
	}
}
