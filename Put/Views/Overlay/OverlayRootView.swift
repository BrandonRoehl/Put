import SwiftUI

/// Root content of the bottom-anchored Putboard overlay.
struct OverlayRootView: View {
    let store: OverlayStore
    let accessController: PasteboardAccessController?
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
            OverlayTopBar(store: store, onShowMenu: onShowMenu)
            if let accessController {
                PasteboardAccessBannerView(
                    status: accessController.status,
                    onOpenSystemSettings: {
                        accessController.openSystemSettings()
                    }
                )
            }
            if let emptyState = store.emptyState {
                EmptyPutboardStateView(state: emptyState)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ClipboardHistoryStrip(store: store)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassEffect(.regular, in: shape)
        .clipShape(shape)
    }
}

#Preview {
    let store = OverlayStore(loader: LocalRegisterLoader.preview())
    store.markPresented()
    return OverlayRootView(store: store, accessController: nil, onShowMenu: {})
        .frame(width: 900, height: 380)
        .padding(32)
        .background(Color.black)
}
