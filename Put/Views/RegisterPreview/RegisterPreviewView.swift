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

    static func maxContentHeight(screenHeight: CGFloat) -> CGFloat {
        max(minimumContentHeight, screenHeight * maxHeightRatio - headerHeight)
    }

    static func clampedContentHeight(
        measured: CGFloat,
        screenHeight: CGFloat
    ) -> CGFloat {
        min(
            max(measured, minimumContentHeight),
            maxContentHeight(screenHeight: screenHeight)
        )
    }
}

/// Full-detail preview of one selected Register, shown in the anchored popover.
struct RegisterPreviewView: View {
    let loaded: LoadedRegister
    let onLocate: (Int) -> Void
    let onWindowNumberChange: (Int?) -> Void

    @State private var contentHeight: CGFloat = 0

    private var presentation: RegisterCardPresentation {
        loaded.presentation
    }

    private var metadata: RegisterCardMetadata {
        presentation.metadata
    }

    private var screenHeight: CGFloat {
        (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.height ?? 900
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 14) {
                    if metadata.items.isEmpty {
                        Text(loaded.snapshot.text ?? "")
                            .font(.system(size: 14, design: .monospaced))
                            .textSelection(.enabled)
                    } else {
                        ForEach(Array(metadata.items.enumerated()), id: \.offset) { _, item in
                            RegisterPreviewItemView(item: item, onLocate: onLocate)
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
                    screenHeight: screenHeight
                )
            )
        }
        .frame(width: RegisterPreviewLayout.width)
        .background(CardPalette.surface)
        .onPreferenceChange(RegisterPreviewContentHeightKey.self) { height in
            contentHeight = height
        }
        .background(RegisterPreviewWindowReader(onWindowNumberChange: onWindowNumberChange))
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: metadata.symbolName)
                .font(.system(size: 16, weight: .semibold))
            VStack(alignment: .leading, spacing: 2) {
                Text(metadata.kindLabel)
                    .font(.system(size: 14, weight: .semibold))
                Text("\(sourceAppName) · \(captureDateText)")
                    .font(.system(size: 11, weight: .medium))
                    .opacity(0.86)
            }
            Spacer(minLength: 0)
            Image(nsImage: presentation.sourceAppIcon.image)
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: RegisterPreviewLayout.headerHeight)
        .background(presentation.sourceAppTint.color)
        .accessibilityElement(children: .combine)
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
