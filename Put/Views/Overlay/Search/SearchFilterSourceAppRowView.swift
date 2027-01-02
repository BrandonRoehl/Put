import SwiftUI

/// Accessible Source app checkbox row for the lazy Search filter list.
struct SearchFilterSourceAppRowView: View {
	let row: SearchFilterSourceAppRow
	let store: OverlayStore

	var body: some View {
		Toggle(
			isOn: Binding(
				get: { store.isSearchSourceAppSelected(row.id) },
				set: {
					store.setSearchSourceAppSelected(row.id, $0)
				}
			)
		) {
			Text(row.option.displayName)
				.font(.system(size: 13))
				.lineLimit(1)
				.truncationMode(.tail)
		}
		.toggleStyle(.checkbox)
		.accessibilityLabel(row.label.accessibilityLabel)
		.accessibilityHint("Limit Search results to this Source app")
		.help(row.label.helpText)
	}
}
