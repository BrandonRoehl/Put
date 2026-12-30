import AppKit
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
        VStack(alignment: .leading, spacing: 10) {
            Text("Search Filters")
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 2)
                .accessibilityAddTraits(.isHeader)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    registerBinsSection
                    Divider()
                    kindsSection
                    Divider()
                    sourceAppsSection
                    Divider()
                    captureDateSection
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

    private var registerBinsSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            sectionHeader("Bins")
            ForEach(store.searchableRegisterBins, id: \.id) { board in
                Toggle(
                    isOn: Binding(
                        get: { store.isSearchRegisterBinSelected(board.id) },
                        set: { store.setSearchRegisterBinSelected(board.id, $0) }
                    )
                ) {
                    HStack(spacing: 6) {
                        Image(systemName: "clipboard.fill")
                            .font(.system(size: 11, weight: .medium))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(tint(for: board))
                            .frame(width: 13)
                            .accessibilityHidden(true)
                        Text(board.name)
                            .font(.system(size: 13))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .toggleStyle(.checkbox)
                .accessibilityLabel(board.name)
                .accessibilityHint("Include this Bin in Search")
            }
        }
    }

    private var kindsSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            sectionHeader("Kinds")
            ForEach(store.searchKindOptions, id: \.self) { kind in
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
        }
    }

    private var sourceAppsSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            sectionHeader("Source apps")
            if store.searchSourceAppOptions.isEmpty {
                Text("No Source apps")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.searchSourceAppOptions) { option in
                    Toggle(
                        isOn: Binding(
                            get: { store.isSearchSourceAppSelected(option.id) },
                            set: { store.setSearchSourceAppSelected(option.id, $0) }
                        )
                    ) {
                        Text(option.displayName)
                            .font(.system(size: 13))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .toggleStyle(.checkbox)
                    .accessibilityLabel(option.displayName)
                    .accessibilityHint("Limit Search results to this Source app")
                }
            }
        }
    }

    private var captureDateSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("Capture date")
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
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }

    private func tint(for board: RegisterBinSnapshot) -> Color {
        board.isClipboardHistory ? RegisterBinPalette.clipboardHistoryColor : board.color.color
    }
}

private struct SearchFilterPopoverWindowReader: NSViewRepresentable {
    let onWindowNumberChange: (Int?) -> Void

    func makeNSView(context: Context) -> SearchFilterPopoverWindowView {
        let view = SearchFilterPopoverWindowView()
        view.onWindowNumberChange = onWindowNumberChange
        return view
    }

    func updateNSView(_ nsView: SearchFilterPopoverWindowView, context: Context) {
        nsView.onWindowNumberChange = onWindowNumberChange
    }
}

private final class SearchFilterPopoverWindowView: NSView {
    var onWindowNumberChange: ((Int?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowNumberChange?(window?.windowNumber)
    }
}
