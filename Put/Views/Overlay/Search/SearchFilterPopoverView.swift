import SwiftUI

/// Grouped Search filters shown beside the expanded Search field.
struct SearchFilterPopoverView: View {
	let store: OverlayStore

	var body: some View {
		content
			.background(
				SearchFilterPopoverWindowReader { windowNumber in
					store.setFilterPopoverWindowNumber(windowNumber)
				}
			)
	}

	private var content: some View {
		let binRows = SearchFilterPopoverRows.bins(
			store.searchableRegisterBins
		)
		let sourceAppRows = SearchFilterPopoverRows.sourceApps(
			store.searchSourceAppOptions
		)
		return VStack(alignment: .leading, spacing: 10) {
			Text("Search Filters")
				.font(.system(size: 13, weight: .semibold))
				.padding(.horizontal, 2)
				.accessibilityAddTraits(.isHeader)

			ScrollView {
				LazyVStack(alignment: .leading, spacing: 7) {
					sectionHeader("Bins")
					ForEach(binRows) { row in
						SearchFilterBinRowView(row: row, store: store)
					}
					sectionDivider
					sectionHeader("Kinds")
					ForEach(store.searchKindOptions, id: \.self) { kind in
						kindRow(kind)
					}
					sectionDivider
					sectionHeader("Source apps")
					if sourceAppRows.isEmpty {
						Text("No Source apps")
							.font(.system(size: 12))
							.foregroundStyle(.secondary)
					} else {
						ForEach(sourceAppRows) { row in
							SearchFilterSourceAppRowView(
								row: row,
								store: store
							)
						}
					}
					sectionDivider
					sectionHeader("Capture date")
					captureDatePicker
				}
				.padding(.horizontal, 2)
				.padding(.vertical, 1)
			}
			.frame(maxHeight: 320)

			Divider()

			HStack {
				Text("\(store.selectedSearchRegisterBinCount) Bins selected")
					.font(.system(size: 11, weight: .medium))
					.foregroundStyle(.secondary)
					.lineLimit(1)
				Spacer(minLength: 0)
				Button("Reset") {
					store.resetSearchFilters()
				}
				.disabled(!store.hasActiveSearchFilters)
				.accessibilityLabel("Reset search filters")
				.help("Reset to the active Bin and clear filters")
			}
		}
		.padding(12)
		.frame(width: 248)
	}

	private func kindRow(_ kind: RegisterKind) -> some View {
		Toggle(
			isOn: Binding(
				get: { store.isSearchKindSelected(kind) },
				set: { store.setSearchKindSelected(kind, $0) }
			)
		) {
			Text(kind.displayName)
				.font(.system(size: 13))
				.lineLimit(1)
		}
		.toggleStyle(.checkbox)
		.accessibilityLabel(kind.displayName)
		.accessibilityHint("Limit Search results to this Register kind")
	}

	private var captureDatePicker: some View {
		Picker(
			"Capture date",
			selection: Binding(
				get: { store.searchFilters.dateFilter },
				set: { store.setSearchDateFilter($0) }
			)
		) {
			ForEach(store.searchDateFilterOptions, id: \.self) { filter in
				Text(filter.displayName).tag(filter)
			}
		}
		.labelsHidden()
		.pickerStyle(.menu)
		.accessibilityLabel("Capture date filter")
		.accessibilityValue(store.searchFilters.dateFilter.displayName)
	}

	private func sectionHeader(_ title: String) -> some View {
		Text(title)
			.font(.system(size: 11, weight: .semibold))
			.foregroundStyle(.secondary)
			.accessibilityAddTraits(.isHeader)
	}

	private var sectionDivider: some View {
		Divider().padding(.vertical, 5)
	}
}
