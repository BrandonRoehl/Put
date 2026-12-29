import SwiftUI

/// Overlay top bar: Putboard tab strip with `+`, and ellipsis menu on the right.
struct OverlayTopBar: View {
    let store: OverlayStore
    let onShowMenu: () -> Void

    @State private var pendingDeletion: PutboardSnapshot?

    var body: some View {
        ZStack {
            PutboardTabStrip(store: store) { board in
                pendingDeletion = board
            }
            .padding(.horizontal, 36)

            HStack {
                Spacer()
                menuButton
            }
            .padding(.trailing, 14)
        }
        .frame(height: OverlayLayout.topBarHeight)
        .padding(.horizontal, 14)
        .alert(
            pendingDeletion.map { "Delete \"\($0.name)\"?" } ?? "Delete Putboard?",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { presented in
                    if !presented { pendingDeletion = nil }
                }
            ),
            presenting: pendingDeletion
        ) { board in
            Button("Delete", role: .destructive) {
                pendingDeletion = nil
                try? store.deletePutboard(id: board.id)
            }
            Button("Cancel", role: .cancel) {
                pendingDeletion = nil
            }
        } message: { _ in
            Text("Its Registers will move back to Clipboard History.")
        }
    }

    private var menuButton: some View {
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
}
