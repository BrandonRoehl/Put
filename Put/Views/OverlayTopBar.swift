import SwiftUI

/// Overlay top bar: Clipboard History tab centered, ellipsis menu on the right.
struct OverlayTopBar: View {
    let onShowMenu: () -> Void

    var body: some View {
        ZStack {
            ClipboardHistoryTab()
            HStack {
                Spacer()
                Button(action: onShowMenu) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Put menu")
                .help("Put menu")
            }
            .padding(.trailing, 14)
        }
        .frame(height: OverlayLayout.topBarHeight)
        .padding(.horizontal, 14)
    }
}

private struct ClipboardHistoryTab: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "clipboard.fill")
                .font(.system(size: 12, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color(white: 0.68))
            Text("Clipboard History")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.95))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.white.opacity(0.16), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}
