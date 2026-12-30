import SwiftUI

/// Overlay top bar: search, Putboard tabs with `+`, and ellipsis menu on the right.
struct OverlayTopBar: View {
    let store: OverlayStore
    let onShowMenu: () -> Void

    @State private var pendingDeletion: PutboardSnapshot?
    @State private var searchQuery = ""
    @State private var isFilterPopoverPresented = false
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
                isFilterPopoverPresented = false
                searchQuery = ""
            }
        }
        .onChange(of: store.searchResetToken) { _, _ in
            searchQuery = ""
        }
        .onChange(of: searchQuery) { _, query in
            store.updateSearchQuery(query)
        }
        .onChange(of: isSearchFocused) { _, focused in
            store.setSearchFieldFocused(focused || isFilterPopoverPresented)
        }
        .onChange(of: isFilterPopoverPresented) { _, presented in
            store.setSearchFieldFocused(isSearchFocused || presented)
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
                filterButton
            }
        }
    }

    private var filterButton: some View {
        Button {
            isFilterPopoverPresented.toggle()
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(
                    systemName: store.hasActiveSearchFilters
                        ? "line.3.horizontal.decrease.circle.fill"
                        : "line.3.horizontal.decrease.circle"
                )
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 28, height: 28)
                .background(
                    Color.primary.opacity(isFilterPopoverPresented ? 0.15 : 0),
                    in: Circle()
                )
                if store.hasActiveSearchFilters {
                    Text("\(store.activeSearchFilterCount)")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(minWidth: 13, minHeight: 13)
                        .background(Color.accentColor, in: Circle())
                        .offset(x: 3, y: -2)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            store.hasActiveSearchFilters
                ? "Search filters, active, \(store.activeSearchFilterCount) active"
                : "Search filters"
        )
        .accessibilityValue(
            store.hasActiveSearchFilters
                ? store.searchFilterAccessibilitySummary
                : "Active Putboard only"
        )
        .help("Search filters")
        .popover(
            isPresented: $isFilterPopoverPresented,
            arrowEdge: .bottom
        ) {
            SearchFilterPopoverView(store: store)
        }
    }

    private var searchButton: some View {
        Button {
            store.toggleSearch()
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 28, height: 28)
                .background(
                    Color.primary.opacity(store.isSearchExpanded ? 0.15 : 0),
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
            text: $searchQuery,
            prompt: Text("Search").foregroundStyle(.secondary)
        )
        .textFieldStyle(.plain)
        .font(.system(size: 13))
        .foregroundStyle(.primary)
        .tint(.primary)
        .focused($isSearchFocused)
        .frame(width: 136)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.12), in: Capsule())
        .onAppear {
            focusSearchField()
        }
        .onSubmit {
            isSearchFocused = true
        }
        .accessibilityLabel("Search Registers")
    }

    private func focusSearchField() {
        Task {
            isSearchFocused = true
        }
    }

    private var menuButton: some View {
        Button(action: onShowMenu) {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Put menu")
        .help("Put menu")
    }
}
