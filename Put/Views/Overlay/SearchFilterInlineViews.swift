import AppKit
import SwiftUI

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
            let nameWidth = min(ceil(measureName(chip.name)), Self.maximumNameWidth)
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

struct SearchFilterChipStrip: View {
    let chips: [SearchFilterChip]
    let layout: SearchFilterChipLayout
    let store: OverlayStore
    let onRemove: (SearchFilterChip) -> Void

    @State private var clippedEdges: Edge.Set = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if layout.overflows {
                scrollingChips
            } else {
                HStack(spacing: SearchFilterChipLayout.spacing) {
                    chipViews
                }
                .fixedSize()
            }
        }
        .frame(width: layout.width)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: chips.count)
    }

    private var chipViews: some View {
        ForEach(chips.enumerated(), id: \.element.id) { index, chip in
            SearchFilterChipView(
                chip: chip,
                nameWidth: layout.nameWidth(at: index, for: chip),
                store: store,
                onRemove: { onRemove(chip) }
            )
            .transition(
                .opacity.combined(with: .scale(scale: 0.85, anchor: .leading))
            )
        }
    }

    private var scrollingChips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: SearchFilterChipLayout.spacing) {
                    chipViews
                }
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.trailing)
            .onScrollGeometryChange(for: Edge.Set.self) { geometry in
                var edges: Edge.Set = []
                if geometry.visibleRect.minX > 0.5 {
                    edges.insert(.leading)
                }
                if geometry.visibleRect.maxX < geometry.contentSize.width - 0.5 {
                    edges.insert(.trailing)
                }
                return edges
            } action: { _, edges in
                clippedEdges = edges
            }
            .mask(edgeFade)
            .onChange(of: chips.last?.id) { _, id in
                guard let id else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                    proxy.scrollTo(id, anchor: .trailing)
                }
            }
        }
    }

    private var edgeFade: some View {
        HStack(spacing: 0) {
            if clippedEdges.contains(.leading) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 14)
            }
            Rectangle().fill(.black)
            if clippedEdges.contains(.trailing) {
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 14)
            }
        }
    }
}

/// Capsule chip shown inside the Search field for one active filter.
private struct SearchFilterChipView: View {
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
                .font(.system(size: SearchFilterChipLayout.fontSize, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: nameWidth, alignment: .leading)
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(isRemoveHovered ? .primary : .secondary)
                    .frame(width: SearchFilterChipLayout.removeWidth, height: 16)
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
    let onHighlight: (Int) -> Void
    let onPick: (SearchFilterSuggestion) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(suggestions.enumerated()), id: \.element.id) {
                index,
                suggestion in
                row(suggestion, isHighlighted: index == highlightedIndex)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        if hovering { onHighlight(index) }
                    }
                    .onTapGesture {
                        onPick(suggestion)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(suggestion.name)
                    .accessibilityAddTraits(index == highlightedIndex ? .isSelected : [])
            }
        }
        .padding(6)
        .frame(width: 248, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.14),
            value: suggestions
        )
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
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.1),
            value: isHighlighted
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
