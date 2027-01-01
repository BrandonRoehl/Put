import AppKit
import SwiftUI

/// Root content of the bottom-anchored RegisterBin overlay.
struct OverlayRootView: View {
    let store: OverlayStore
    let accessController: PasteboardAccessController?
    let onShowMenu: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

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
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(OverlaySurfaceModifier(shape: shape, reduceTransparency: reduceTransparency))
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    Color.primary.opacity(
                        colorSchemeContrast == .increased ? 0.45 : 0.16
                    ),
                    lineWidth: 1
                )
            }
    }

    private var content: some View {
        VStack(spacing: 0) {
            OverlayTopBar(store: store, onShowMenu: onShowMenu)
                .zIndex(1)
            if let accessController {
                PasteboardAccessBannerView(
                    status: accessController.status,
                    onOpenSystemSettings: {
                        accessController.openSystemSettings()
                    }
                )
            }
            if let emptyState = store.emptyState {
                EmptyRegisterBinStateView(state: emptyState)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ClipboardHistoryStrip(store: store)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

/// Applies Liquid Glass, or a solid surface when Reduce Transparency is on.
private struct OverlaySurfaceModifier: ViewModifier {
    let shape: UnevenRoundedRectangle
    let reduceTransparency: Bool

    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(shape.fill(Color(nsColor: .windowBackgroundColor)))
        } else {
            content.glassEffect(.regular, in: shape)
        }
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
