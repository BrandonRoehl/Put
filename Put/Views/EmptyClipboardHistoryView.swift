import SwiftUI

/// Empty Clipboard History state shown until Register capture arrives.
struct EmptyClipboardHistoryView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "document.on.clipboard.fill")
                .font(.system(size: 38, weight: .regular))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.white.opacity(0.88))
                .accessibilityHidden(true)
            Text("Copy something and it will appear here.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.82))
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .accessibilityElement(children: .combine)
    }
}
