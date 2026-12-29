import SwiftUI

/// Empty state for Clipboard History or a custom Putboard.
struct EmptyPutboardStateView: View {
    let state: PutboardEmptyState

    var body: some View {
        VStack(spacing: 12) {
            symbol
                .foregroundStyle(.white.opacity(0.88))
                .accessibilityHidden(true)
            Text(state.message)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.82))
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var symbol: some View {
        switch state {
        case .clipboardHistory:
            Image(AppSymbols.appTitlebarImageName)
                .resizable()
                .scaledToFit()
                .frame(width: 42, height: 42)
        case .customPutboard:
            Image(systemName: "clipboard.fill")
                .font(.system(size: 38, weight: .regular))
                .symbolRenderingMode(.hierarchical)
        case .noSearchResults:
            Image(systemName: "magnifyingglass")
                .font(.system(size: 34, weight: .regular))
        }
    }
}
