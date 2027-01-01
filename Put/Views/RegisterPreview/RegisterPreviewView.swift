import AppKit
import SwiftUI

/// Layout constants for the Register preview popover.
nonisolated enum RegisterPreviewLayout {
    static let width: CGFloat = 640
    static let headerHeight: CGFloat = 64
    static let maxHeightRatio: CGFloat = 0.7
    static let minimumContentHeight: CGFloat = 56
    static let maximumImageHeight: CGFloat = 420
    static let maximumImagePixelSize = 2048

    static func headerHeight(forScale scale: CGFloat) -> CGFloat {
        max(headerHeight, headerHeight * scale)
    }

    static func maxContentHeight(screenHeight: CGFloat) -> CGFloat {
        maxContentHeight(screenHeight: screenHeight, headerHeight: headerHeight)
    }

    static func maxContentHeight(
        screenHeight: CGFloat,
        headerHeight: CGFloat
    ) -> CGFloat {
        max(minimumContentHeight, screenHeight * maxHeightRatio - headerHeight)
    }

    static func clampedContentHeight(
        measured: CGFloat,
        screenHeight: CGFloat,
        headerHeight: CGFloat = RegisterPreviewLayout.headerHeight
    ) -> CGFloat {
        min(
            max(measured, minimumContentHeight),
            maxContentHeight(screenHeight: screenHeight, headerHeight: headerHeight)
        )
    }
}

/// Full-detail preview of one selected Register, shown in the anchored popover.
struct RegisterPreviewView: View {
    let loaded: LoadedRegister
    let onLocate: (Int) -> Void
    let onWindowNumberChange: (Int?) -> Void
    var highlightQuery: String = ""

    @State private var contentHeight: CGFloat = 0
    @State private var indexedPreview: (revision: UUID, layout: RegisterPreviewSearchLayout)?
    @State private var scrollPosition = ScrollPosition(idType: Int.self)
    @State private var scrollTarget = SearchHighlightPreparation<Int?>()
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale

    private var presentation: RegisterCardPresentation {
        loaded.presentation
    }

    private var metadata: RegisterCardMetadata {
        presentation.metadata
    }

    private var screenHeight: CGFloat {
        (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.height ?? 900
    }

    private var scale: CGFloat {
        SystemTextSize.shared.scale
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            previewContent
        }
        .frame(width: RegisterPreviewLayout.width)
        .background(CardPalette.surface)
        .onPreferenceChange(RegisterPreviewContentHeightKey.self) { height in
            contentHeight = height
        }
        .background(RegisterPreviewWindowReader(onWindowNumberChange: onWindowNumberChange))
    }

    private var contentItems: [RegisterPreviewContentItem] {
        presentation.previewItems.isEmpty
            ? [.text(loaded.snapshot.text ?? "")]
            : presentation.previewItems
    }

    private var contentHeightLimit: CGFloat {
        RegisterPreviewLayout.clampedContentHeight(
            measured: contentHeight,
            screenHeight: screenHeight,
            headerHeight: RegisterPreviewLayout.headerHeight(forScale: scale)
        )
    }

    private var highlightRequest: SearchHighlightRequest {
        SearchHighlightRequest(
            revision: presentation.revision,
            query: highlightQuery,
            locale: locale
        )
    }

    @ViewBuilder private var previewContent: some View {
        if highlightQuery.isEmpty {
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 14) {
                    let items = contentItems
                    ForEach(items.indices, id: \.self) { index in
                        RegisterPreviewItemView(item: items[index], fontScale: scale, onLocate: onLocate)
                    }
                }
                .modifier(RegisterPreviewContentInsets())
            }
            .frame(height: contentHeightLimit)
        } else if let indexedPreview, indexedPreview.revision == presentation.revision {
            searchedPreview(indexedPreview.layout)
        } else {
            let revision = presentation.revision
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, minHeight: RegisterPreviewLayout.minimumContentHeight)
                .task(id: revision, priority: .userInitiated) {
                    guard let layout = try? await RegisterPreviewSearchLayout.prepare(contentItems),
                        !Task.isCancelled
                    else { return }
                    indexedPreview = (revision, layout)
                }
        }
    }

    private func searchedPreview(_ layout: RegisterPreviewSearchLayout) -> some View {
        let request = highlightRequest
        return ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(layout.rows, id: \.self) { row in
                    searchedRow(layout.row(at: row), first: row == layout.rows.lowerBound)
                }
            }
            .scrollTargetLayout()
            .modifier(RegisterPreviewContentInsets())
        }
        .frame(height: contentHeightLimit)
        .scrollPosition($scrollPosition, anchor: .top)
        .task(id: request, priority: .userInitiated) {
            await scrollTarget.prepare(request) {
                try await layout.firstMatchRow(query: request.query, locale: request.locale)
            }
        }
        .onChange(of: scrollTarget.result?.request, initial: true) {
            guard let result = scrollTarget.result,
                result.request == request,
                let row = result.value,
                layout.rows.contains(row)
            else { return }
            // The ID belongs to the installed scroll target layout; the row
            // need not be instantiated before SwiftUI can scroll to it.
            scrollPosition.scrollTo(id: row, anchor: .top)
        }
        .onDisappear { scrollTarget.invalidate() }
    }

    @ViewBuilder private func searchedRow(
        _ row: RegisterPreviewSearchLayout.Row,
        first: Bool
    ) -> some View {
        switch row {
        case .line(let text, let isMonospaced, let startsItem, let context):
            RegisterPreviewTextLine(
                text: text,
                fontSize: 14 * scale,
                isMonospaced: isMonospaced,
                highlightQuery: highlightQuery,
                highlightRevision: presentation.revision,
                highlightContext: context
            )
            .padding(.top, startsItem && !first ? 14 : 0)
        case .item(let item):
            RegisterPreviewItemView(
                item: item,
                fontScale: scale,
                onLocate: onLocate,
                highlightQuery: highlightQuery,
                highlightRevision: presentation.revision
            )
            .padding(.top, first ? 0 : 14)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: metadata.symbolName)
                .font(.system(size: 16 * scale, weight: .semibold))
                .help(metadata.kindLabel)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(sourceAppName)
                    .font(.system(size: 14 * scale, weight: .semibold))
                    .lineLimit(1)
                Text(captureDateText)
                    .font(.system(size: 11 * scale, weight: .medium))
            }
            Spacer(minLength: 0)
            Image(nsImage: presentation.sourceAppIcon.image)
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
        }
        .foregroundStyle(presentation.sourceAppTint.foregroundColor(in: colorScheme))
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: RegisterPreviewLayout.headerHeight(forScale: scale))
        .background(presentation.sourceAppTint.color(in: colorScheme))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(metadata.kindLabel), \(sourceAppName), \(captureDateText)"))
    }

    private var sourceAppName: String {
        loaded.snapshot.sourceAppName ?? "Unknown app"
    }

    private var captureDateText: String {
        guard let date = loaded.snapshot.captureTime else {
            return presentation.captureTimeText
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

private struct RegisterPreviewContentInsets: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(
                        key: RegisterPreviewContentHeightKey.self,
                        value: geometry.size.height
                    )
                }
            }
    }
}

private struct RegisterPreviewContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct RegisterPreviewWindowReader: NSViewRepresentable {
    let onWindowNumberChange: (Int?) -> Void

    func makeNSView(context: Context) -> RegisterPreviewWindowView {
        let view = RegisterPreviewWindowView()
        view.onWindowNumberChange = onWindowNumberChange
        return view
    }

    func updateNSView(_ nsView: RegisterPreviewWindowView, context: Context) {
        nsView.onWindowNumberChange = onWindowNumberChange
    }
}

private final class RegisterPreviewWindowView: NSView {
    var onWindowNumberChange: ((Int?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowNumberChange?(window?.windowNumber)
    }
}
