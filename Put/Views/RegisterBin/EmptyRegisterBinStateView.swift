import SwiftUI

/// Empty state for Clipboard History or a custom RegisterBin.
struct EmptyRegisterBinStateView: View {
    let state: RegisterBinEmptyState

    var body: some View {
        VStack(spacing: 12) {
            symbol
                .foregroundStyle(.primary)
                .accessibilityHidden(true)
            Text(state.message)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.78))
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
        case .customRegisterBin:
            Image(systemName: "square.stack.fill")
                .font(.system(size: 38, weight: .regular))
                .symbolRenderingMode(.hierarchical)
        case .noSearchResults:
            Image(systemName: "magnifyingglass")
                .font(.system(size: 34, weight: .regular))
        }
    }
}
