import SwiftUI

/// Overlay top bar: search, Putboard tabs with `+`, and ellipsis menu on the right.
struct OverlayTopBar: View {
    let store: OverlayStore
    let onShowMenu: () -> Void

    @State private var pendingDeletion: PutboardSnapshot?
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        ZStack {
            PutboardTabStrip(store: store, leading: searchControls) { board in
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
        .onChange(of: store.isSearchExpanded) { _, expanded in
            if expanded {
                focusSearchField()
            } else {
                isSearchFocused = false
            }
        }
        .onAppear {
            if store.isSearchExpanded {
                focusSearchField()
            }
        }
    }

    @ViewBuilder
    private var searchControls: some View {
        HStack(spacing: 6) {
            searchButton
            if store.isSearchExpanded {
                searchField
            }
        }
    }

    private var searchButton: some View {
        Button {
            store.toggleSearch()
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(store.isSearchExpanded ? 1 : 0.9))
                .frame(width: 28, height: 28)
                .background(
                    Color.white.opacity(store.isSearchExpanded ? 0.18 : 0),
                    in: Circle()
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(store.isSearchExpanded ? "Close search" : "Search")
        .help(store.isSearchExpanded ? "Close search" : "Search")
    }

    private var searchField: some View {
        TextField(
            "",
            text: Binding(
                get: { store.searchQuery },
                set: { store.updateSearchQuery($0) }
            ),
            prompt: Text("Search").foregroundStyle(.white.opacity(0.6))
        )
        .textFieldStyle(.plain)
        .font(.system(size: 13))
        .foregroundStyle(.white)
        .tint(.white)
        .focused($isSearchFocused)
        .frame(width: 170)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.16), in: Capsule())
        .onAppear {
            focusSearchField()
        }
        .onSubmit {
            isSearchFocused = true
        }
        .accessibilityLabel("Search Registers")
    }

    private func focusSearchField() {
        Task { @MainActor in
            isSearchFocused = true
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
