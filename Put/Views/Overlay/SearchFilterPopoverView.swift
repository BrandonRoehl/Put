import AppKit
import SwiftUI

/// Putboard scope filter shown beside the expanded Search field.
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
            Text("Search Putboards")
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 2)

            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(store.searchablePutboards, id: \.id) { board in
                        Toggle(
                            isOn: Binding(
                                get: { store.isSearchPutboardSelected(board.id) },
                                set: { store.setSearchPutboardSelected(board.id, $0) }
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
                        .accessibilityHint("Include this Putboard in Search")
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 1)
            }
            .frame(maxHeight: 220)

            Divider()

            HStack {
                Text("\(store.selectedSearchPutboardCount) selected")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button("Reset") {
                    store.resetSearchFilters()
                }
                .disabled(!store.hasActiveSearchFilters)
                .accessibilityLabel("Reset Putboard filters")
                .help("Reset to the active Putboard")
            }
        }
        .padding(12)
        .frame(width: 240)
    }

    private func tint(for board: PutboardSnapshot) -> Color {
        board.isClipboardHistory ? PutboardPalette.clipboardHistoryColor : board.color.color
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
