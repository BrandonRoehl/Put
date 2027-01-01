import AppKit
import SwiftUI

/// Capsule chip shown inside the Search field for one active filter.
struct SearchFilterChipView: View {
    let chip: SearchFilterChip
    let store: OverlayStore
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            icon
                .frame(width: 12, height: 12)
                .accessibilityHidden(true)
            Text(chip.name)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 110, alignment: .leading)
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 12, height: 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove filter")
            .accessibilityValue(chip.name)
            .help("Remove \(chip.name) filter")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color.accentColor.opacity(0.22), in: Capsule())
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var icon: some View {
        switch chip.value {
        case .app(let id):
            Image(nsImage: SourceAppIconResolver.icon(forBundleID: id.bundleIdentifier))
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
        guard let board = store.searchableRegisterBins.first(where: { $0.id == id }) else {
            return .gray
        }
        return board.isClipboardHistory
            ? RegisterBinPalette.clipboardHistoryColor
            : board.color.color
    }
}

/// Autocomplete list shown below the Search field while a filter token is typed.
struct SearchFilterSuggestionListView: View {
    let suggestions: [SearchFilterSuggestion]
    let highlightedIndex: Int
    let store: OverlayStore
    let onPick: (SearchFilterSuggestion) -> Void

    var body: some View {
        ScrollView(.vertical, showsIndicators: suggestions.count > 7) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(suggestions.enumerated()), id: \.element.id) {
                    index,
                    suggestion in
                    row(suggestion, isHighlighted: index == highlightedIndex)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            onPick(suggestion)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(suggestion.name)
                        .accessibilityAddTraits(index == highlightedIndex ? .isSelected : [])
                }
            }
            .padding(4)
        }
        .frame(width: 248)
        .frame(maxHeight: 232)
        .background(
            .regularMaterial,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
    }

    private func row(
        _ suggestion: SearchFilterSuggestion,
        isHighlighted: Bool
    ) -> some View {
        HStack(spacing: 7) {
            icon(for: suggestion)
                .frame(width: 14, height: 14)
                .accessibilityHidden(true)
            Text(suggestion.name)
                .font(.system(size: 12, weight: isHighlighted ? .semibold : .regular))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(
            Color.accentColor.opacity(isHighlighted ? 0.22 : 0),
            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
        )
    }

    @ViewBuilder private func icon(for suggestion: SearchFilterSuggestion) -> some View {
        switch suggestion.value {
        case .app(let id):
            Image(nsImage: SourceAppIconResolver.icon(forBundleID: id.bundleIdentifier))
                .resizable()
                .interpolation(.high)
        case .kind(let kind):
            Image(systemName: kind.filterSymbolName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary)
        case .bin(let id):
            if let board = store.searchableRegisterBins.first(where: { $0.id == id }) {
                Image(systemName: "clipboard.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(
                        board.isClipboardHistory
                            ? RegisterBinPalette.clipboardHistoryColor
                            : board.color.color
                    )
            } else {
                Image(systemName: "clipboard.fill")
                    .font(.system(size: 11, weight: .semibold))
            }
        }
    }
}

extension RegisterKind {
    /// Small icon used by inline Search filter chips and suggestions.
    var filterSymbolName: String {
        switch self {
        case .text: "text.page"
        case .richText: "richtext.page"
        case .link: "link"
        case .image: "photo"
        case .files: "text.rectangle.page"
        }
    }
}
