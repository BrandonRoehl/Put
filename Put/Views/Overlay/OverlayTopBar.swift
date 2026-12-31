import SwiftUI

/// Overlay top bar: search, RegisterBin tabs with `+`, and ellipsis menu on the right.
struct OverlayTopBar: View {
    let store: OverlayStore
    let onShowMenu: () -> Void

    @State private var pendingDeletion: RegisterBinSnapshot?
    @State private var searchQuery = ""
    @State private var isFilterPopoverPresented = false
    @FocusState private var isSearchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            RegisterBinTabStrip(store: store, leading: searchControls) { board in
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
            pendingDeletion.map { "Delete \"\($0.name)\"?" } ?? "Delete Bin?",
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
                try? store.deleteRegisterBin(id: board.id)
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
                    .transition(
                        .opacity.combined(
                            with: .scale(scale: 0.94, anchor: .leading)
                        )
                    )
                filterButton
            }
        }
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.16),
            value: store.isSearchExpanded
        )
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
        .buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(
            store.hasActiveSearchFilters
                ? "Search filters, active, \(store.activeSearchFilterCount) active"
                : "Search filters"
        )
        .accessibilityValue(
            store.hasActiveSearchFilters
                ? store.searchFilterAccessibilitySummary
                : "Active Bin only"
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
        OverlayIconButton(
            systemName: "magnifyingglass",
            label: store.isSearchExpanded ? "Close search" : "Search",
            isActive: store.isSearchExpanded
        ) {
            store.toggleSearch()
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            TextField(
                "",
                text: $searchQuery,
                prompt: Text("Search").foregroundStyle(.secondary)
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(.primary)
            .tint(.primary)
            .accessibilityLabel("Search Registers")
            .focused($isSearchFocused)
            .onSubmit {
                isSearchFocused = true
            }
            if store.hasSearchCriteria {
                Button {
                    store.collapseSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
                .accessibilityLabel("Clear and close search")
                .help("Clear and close search")
            }
        }
        .frame(width: 136)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.12), in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(
                    Color.accentColor.opacity(isSearchFocused ? 0.8 : 0),
                    lineWidth: 2
                )
        }
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.12),
            value: isSearchFocused
        )
        .onAppear {
            focusSearchField()
        }
    }

    private func focusSearchField() {
        Task {
            isSearchFocused = true
        }
    }

    private var menuButton: some View {
        OverlayIconButton(
            systemName: "ellipsis",
            label: "Put menu",
            iconSize: 14,
            action: onShowMenu
        )
    }
}

/// Icon-only top bar button with hover feedback and an active state.
private struct OverlayIconButton: View {
    let systemName: String
    let label: String
    var isActive = false
    var iconSize: CGFloat = 13
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 28, height: 28)
                .background(
                    Color.primary.opacity(backgroundOpacity),
                    in: Circle()
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.12),
            value: isHovered
        )
        .accessibilityLabel(label)
        .help(label)
    }

    private var backgroundOpacity: Double {
        if isActive { return 0.15 }
        return isHovered ? 0.1 : 0
    }
}
