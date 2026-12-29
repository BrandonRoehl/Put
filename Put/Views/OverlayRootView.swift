import SwiftUI

/// Root content of the bottom-anchored Putboard overlay.
struct OverlayRootView: View {
    let onShowMenu: () -> Void

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: OverlayLayout.cornerRadius,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: OverlayLayout.cornerRadius,
            style: .continuous
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            OverlayTopBar(onShowMenu: onShowMenu)
            EmptyClipboardHistoryView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassEffect(.regular, in: shape)
        .clipShape(shape)
    }
}

#Preview {
    OverlayRootView(onShowMenu: {})
        .frame(width: 900, height: 380)
        .padding(32)
        .background(Color.black)
}
