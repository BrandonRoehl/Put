import SwiftUI

/// Accessible Register Bin checkbox row for the lazy Search filter list.
struct SearchFilterBinRowView: View {
	let row: SearchFilterBinRow
	let store: OverlayStore

	var body: some View {
		Toggle(
			isOn: Binding(
				get: { store.isSearchRegisterBinSelected(row.id) },
				set: {
					store.setSearchRegisterBinSelected(row.id, $0)
				}
			)
		) {
			HStack(spacing: 6) {
				Image(systemName: "clipboard.fill")
					.font(.system(size: 11, weight: .medium))
					.symbolRenderingMode(.hierarchical)
					.foregroundStyle(tint)
					.frame(width: 13)
					.accessibilityHidden(true)
				Text(row.board.name)
					.font(.system(size: 13))
					.lineLimit(1)
					.truncationMode(.tail)
			}
		}
		.toggleStyle(.checkbox)
		.accessibilityLabel(row.label.accessibilityLabel)
		.accessibilityHint("Include this Bin in Search")
		.help(row.label.helpText)
	}

	private var tint: Color {
		row.board.isClipboardHistory
			? RegisterBinPalette.clipboardHistoryColor : row.board.color.color
	}
}
