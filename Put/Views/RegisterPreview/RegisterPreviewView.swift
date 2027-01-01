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
    @Environment(\.colorScheme) private var colorScheme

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
            ScrollViewReader { scrollProxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if presentation.previewItems.isEmpty {
                            RegisterPreviewPlainTextLines(
                                text: loaded.snapshot.text ?? "",
                                fontSize: 14 * scale,
                                highlightQuery: highlightQuery,
                                itemIndex: 0
                            )
                        } else {
                            ForEach(
                                Array(presentation.previewItems.enumerated()),
                                id: \.offset
                            ) { index, item in
                                RegisterPreviewItemView(
                                    item: item,
                                    fontScale: scale,
                                    onLocate: onLocate,
                                    highlightQuery: highlightQuery,
                                    itemIndex: index
                                )
                                .id(
                                    RegisterPreviewScrollAnchor(
                                        itemIndex: index,
                                        lineIndex: nil
                                    )
                                )
                            }
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        GeometryReader { geometry in
                            Color.clear.preference(
                                key: RegisterPreviewContentHeightKey.self,
                                value: geometry.size.height
                            )
                        }
                    )
                }
                .frame(
                    height: RegisterPreviewLayout.clampedContentHeight(
                        measured: contentHeight,
                        screenHeight: screenHeight,
                        headerHeight: RegisterPreviewLayout.headerHeight(forScale: scale)
                    )
                )
                .task(id: scrollTarget) {
                    guard let target = scrollTarget else { return }
                    try? await Task.sleep(for: .milliseconds(40))
                    guard !Task.isCancelled else { return }
                    scrollProxy.scrollTo(target, anchor: .top)
                }
            }
        }
        .frame(width: RegisterPreviewLayout.width)
        .background(CardPalette.surface)
        .onPreferenceChange(RegisterPreviewContentHeightKey.self) { height in
            contentHeight = height
        }
        .background(RegisterPreviewWindowReader(onWindowNumberChange: onWindowNumberChange))
    }

    /// First matching preview line (or one line above it for context) to scroll into view.
    private var scrollTarget: RegisterPreviewScrollAnchor? {
        guard !highlightQuery.isEmpty else { return nil }
        let items = presentation.previewItems
        if items.isEmpty {
            return textScrollTarget(
                text: loaded.snapshot.text ?? "",
                itemIndex: 0
            )
        }
        for (index, item) in items.enumerated() {
            switch item {
            case .text(let text):
                if let target = textScrollTarget(text: text, itemIndex: index) {
                    return target
                }
            case .richText(_, let plainText):
                if let target = textScrollTarget(text: plainText, itemIndex: index) {
                    return target
                }
            case .link(let text):
                if SearchMatchHighlight.firstMatchOffset(of: highlightQuery, in: text) != nil {
                    return RegisterPreviewScrollAnchor(itemIndex: index, lineIndex: nil)
                }
            case .file(let name, _, _, _):
                if SearchMatchHighlight.firstMatchOffset(of: highlightQuery, in: name) != nil {
                    return RegisterPreviewScrollAnchor(itemIndex: index, lineIndex: nil)
                }
            case .image:
                continue
            }
        }
        return nil
    }

    private func textScrollTarget(
        text: String,
        itemIndex: Int
    ) -> RegisterPreviewScrollAnchor? {
        guard
            let first = SearchMatchHighlight.firstMatchOffset(
                of: highlightQuery,
                in: text
            )
        else { return nil }
        let prefix = text.prefix(first)
        let matchLine = prefix.reduce(0) { count, character in
            character == "\n" ? count + 1 : count
        }
        return RegisterPreviewScrollAnchor(
            itemIndex: itemIndex,
            lineIndex: max(0, matchLine - 1)
        )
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
