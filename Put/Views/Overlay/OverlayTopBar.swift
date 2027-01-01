import SwiftUI

/// Overlay top bar: search, RegisterBin tabs with `+`, and ellipsis menu on the right.
struct OverlayTopBar: View {
    let store: OverlayStore
    let onShowMenu: () -> Void

    @State private var pendingDeletion: RegisterBinSnapshot?
    @State private var searchText = ""
    @State private var isSuggestionListDismissed = false
    @State private var highlightedSuggestionIndex = 0
    @State private var isFilterPopoverPresented = false
    @State private var isSearchFocused = false
    @State private var isFilterButtonHovered = false
    @State private var isFocusSearchHovered = false
    @State private var isClearHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            RegisterBinTabStrip(store: store) { board in
                pendingDeletion = board
            }
            .padding(.horizontal, 36)

            HStack {
                searchControls
                Spacer()
            }
            // Match the first Register card's leading inset.
            .padding(.leading, 6)
            .zIndex(2)

            HStack {
                Spacer()
                menuButton
            }
            .padding(.trailing, 14)
        }
        .offset(y: OverlayLayout.topBarContentOffset)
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
            let historyName =
                store.registerBins.first(where: { $0.isClipboardHistory })?.name
                ?? "Clipboard History"
            Text("Its Registers will move back to \(historyName).")
        }
        .onChange(of: store.isSearchExpanded) { _, expanded in
            if expanded {
                focusSearchField()
            } else {
                isSearchFocused = false
                isFilterPopoverPresented = false
                clearSearchInput()
            }
        }
        .onChange(of: store.searchResetToken) { _, _ in
            clearSearchInput()
        }
        .onChange(of: store.searchSeedToken) { _, _ in
            let seed = store.searchSeedText
            guard !seed.isEmpty else { return }
            searchText = seed
            isSuggestionListDismissed = false
            highlightedSuggestionIndex = 0
        }
        .onChange(of: store.searchFocusToken) { _, _ in
            guard store.isSearchExpanded else { return }
            focusSearchField()
        }
        .onChange(of: store.searchTypedTextToken) { _, _ in
            let typed = store.takePendingSearchTypedText()
            guard !typed.isEmpty, store.isSearchExpanded else { return }
            updateSearchText(searchText + typed)
            focusSearchField()
        }
        .onChange(of: isSearchFocused) { _, focused in
            store.setSearchFieldFocused(focused || isFilterPopoverPresented)
        }
        .onChange(of: isFilterPopoverPresented) { _, presented in
            store.setFilterPopoverPresented(presented)
            store.setSearchFieldFocused(isSearchFocused || presented)
        }
        .onChange(of: store.filterPopoverDismissToken) { _, _ in
            isFilterPopoverPresented = false
        }
        .onChange(of: suggestionListPresented) { _, presented in
            store.setSuggestionListPresented(presented)
        }
        .onChange(of: store.suggestionListDismissToken) { _, _ in
            dismissSuggestionList()
        }
        .onAppear {
            store.setFilterPopoverPresented(isFilterPopoverPresented)
            store.setSuggestionListPresented(suggestionListPresented)
            if store.isSearchExpanded {
                focusSearchField()
            }
        }
    }

    @ViewBuilder
    private var searchControls: some View {
        HStack(spacing: 6) {
            if store.isSearchExpanded {
                searchField
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(
                                with: .scale(scale: 0.2, anchor: .leading)
                            ),
                            removal: .opacity.combined(
                                with: .scale(scale: 0.2, anchor: .leading)
                            )
                        )
                    )
            } else {
                searchButton
                    .transition(.opacity)
            }
        }
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.18),
            value: store.isSearchExpanded
        )
        .zIndex(2)
    }

    private var trailingToken: SearchFilterTokenInput? {
        SearchFilterTokenParser.trailingToken(in: searchText)
    }

    private var activeToken: SearchFilterTokenInput? {
        guard !isSuggestionListDismissed else { return nil }
        return trailingToken
    }

    private var activePlainWord: SearchFilterPlainWord? {
        guard !isSuggestionListDismissed else { return nil }
        return SearchFilterTokenParser.trailingPlainWord(in: searchText)
    }

    private var activeSuggestions: [SearchFilterSuggestion] {
        if let token = activeToken {
            return store.searchFilterSuggestions(
                for: token.kind,
                prefix: token.value,
                limit: 3
            )
        }
        guard let word = activePlainWord else { return [] }
        return store.searchFilterSuggestions(prefix: word.value, limit: 3)
    }

    private var suggestionListPresented: Bool {
        store.isSearchExpanded && !activeSuggestions.isEmpty
    }

    private var suggestionPopoverBinding: Binding<Bool> {
        Binding(
            get: { suggestionListPresented },
            set: { presented in
                if !presented, store.isSearchExpanded, !activeSuggestions.isEmpty {
                    dismissSuggestionList()
                }
            }
        )
    }

    private func dismissSuggestionList() {
        isSuggestionListDismissed = true
        highlightedSuggestionIndex = 0
        if activeToken != nil {
            store.updateSearchQuery(
                SearchFilterTokenParser.queryText(
                    in: searchText,
                    activeToken: nil
                )
            )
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
                    Color.primary.opacity(
                        isFilterPopoverPresented
                            ? 0.15
                            : (isFilterButtonHovered ? 0.1 : 0)
                    ),
                    in: Circle()
                )
                if store.hasActiveSearchFilters {
                    Text("\(store.activeSearchFilterCount)")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(minWidth: 13, minHeight: 13)
                        .background(Color.accentColor, in: Circle())
                        .offset(x: 1, y: 0)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.16),
                value: store.activeSearchFilterCount
            )
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.12),
                value: isFilterButtonHovered
            )
        }
        .buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
        .onHover { hovering in
            isFilterButtonHovered = hovering
        }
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

    private var showsFilterInSearchField: Bool {
        store.isSearchFieldFocused || store.hasActiveSearchFilters
    }

    private var leadingSearchAccessory: some View {
        ZStack {
            if showsFilterInSearchField {
                filterButton
                    .transition(.opacity.combined(with: .scale(scale: 0.7)))
            } else {
                Button {
                    focusSearchField()
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(
                            Color.primary.opacity(isFocusSearchHovered ? 0.1 : 0),
                            in: Circle()
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
                .onHover { hovering in
                    isFocusSearchHovered = hovering
                }
                .animation(
                    reduceMotion ? nil : .easeOut(duration: 0.12),
                    value: isFocusSearchHovered
                )
                .accessibilityLabel("Focus search")
                .help("Focus search")
                .transition(.opacity.combined(with: .scale(scale: 0.7)))
            }
        }
        .frame(width: 28, height: 28)
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.16),
            value: showsFilterInSearchField
        )
    }

    private var searchField: some View {
        let chips = store.searchFilterChips
        let contentWidth = searchFieldContentWidth(chips: chips)
        let overflows = searchFieldRawContentWidth(chips: chips) > 310
        return HStack(spacing: 0) {
            leadingSearchAccessory
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(chips) { chip in
                            SearchFilterChipView(
                                chip: chip,
                                store: store,
                                onRemove: {
                                    store.removeSearchFilterValue(chip.value)
                                    focusSearchField()
                                }
                            )
                            .transition(
                                .opacity.combined(
                                    with: .scale(scale: 0.85, anchor: .leading)
                                )
                            )
                        }
                        SearchTokenTextField(
                            text: Binding(
                                get: { searchText },
                                set: { updateSearchText($0) }
                            ),
                            isFocused: $isSearchFocused,
                            placeholder: "Search",
                            fontSize: 13,
                            onDeleteBackwardWhenEmpty: {
                                guard let last = store.searchFilterChips.last else {
                                    return false
                                }
                                store.removeSearchFilterValue(last.value)
                                return true
                            },
                            onMoveSuggestion: { delta in
                                moveSuggestionSelection(by: delta)
                            },
                            onCommitSuggestion: {
                                if commitHighlightedSuggestion() {
                                    return true
                                }
                                endSearchFieldEditing()
                                return true
                            },
                            onEscape: {
                                if !activeSuggestions.isEmpty {
                                    dismissSuggestionList()
                                    return true
                                }
                                store.collapseSearch()
                                return true
                            }
                        )
                        .frame(
                            width: searchTextWidth(hasChips: !chips.isEmpty),
                            height: 18
                        )
                        if !searchText.isEmpty {
                            clearSearchButton
                                .transition(
                                    .opacity.combined(with: .scale(scale: 0.6))
                                )
                        }
                        Color.clear
                            .frame(width: 1, height: 1)
                            .id("searchFieldEnd")
                    }
                    .padding(.trailing, 8)
                    .padding(.vertical, 5)
                    .animation(
                        reduceMotion ? nil : .easeOut(duration: 0.18),
                        value: chips
                    )
                }
                .frame(width: contentWidth)
                .mask(chipEdgeMask(overflows: overflows))
                .onChange(of: searchText) { _, _ in
                    scrollSearchFieldToEnd(proxy: proxy)
                }
                .onChange(of: chips) { _, _ in
                    scrollSearchFieldToEnd(proxy: proxy)
                }
            }
        }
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
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.18),
            value: contentWidth
        )
        .popover(
            isPresented: suggestionPopoverBinding,
            arrowEdge: .top
        ) {
            SearchFilterSuggestionListView(
                suggestions: activeSuggestions,
                highlightedIndex: highlightedSuggestionIndex,
                store: store,
                onHighlight: { index in
                    highlightedSuggestionIndex = index
                },
                onPick: { suggestion in
                    commit(suggestion)
                }
            )
        }
        .onAppear {
            focusSearchField()
        }
    }

    private func scrollSearchFieldToEnd(proxy: ScrollViewProxy) {
        if reduceMotion {
            proxy.scrollTo("searchFieldEnd", anchor: .trailing)
        } else {
            withAnimation(.easeOut(duration: 0.16)) {
                proxy.scrollTo("searchFieldEnd", anchor: .trailing)
            }
        }
    }

    @ViewBuilder
    private func chipEdgeMask(overflows: Bool) -> some View {
        if overflows {
            HStack(spacing: 0) {
                LinearGradient(
                    colors: [.clear, .black],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 14)
                Rectangle().fill(Color.black)
                LinearGradient(
                    colors: [.black, .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 14)
            }
        } else {
            Rectangle().fill(Color.black)
        }
    }

    private var clearSearchButton: some View {
        Button {
            clearSearchInput()
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(isClearHovered ? .primary : .secondary)
                .frame(width: 18, height: 18)
                .background(
                    Color.primary.opacity(isClearHovered ? 0.1 : 0),
                    in: Circle()
                )
                .contentShape(Circle())
        }
        .buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
        .onHover { hovering in
            isClearHovered = hovering
        }
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.1),
            value: isClearHovered
        )
        .accessibilityLabel("Clear search")
        .help("Clear search")
    }

    private func searchTextWidth(hasChips: Bool) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 13)
        let measured = (searchText as NSString).size(withAttributes: [.font: font]).width
        let minimum: CGFloat = hasChips ? 96 : 108
        return min(max(measured + 10, minimum), 300)
    }

    private func searchFieldContentWidth(chips: [SearchFilterChip]) -> CGFloat {
        min(max(searchFieldRawContentWidth(chips: chips), 92), 310)
    }

    private func searchFieldRawContentWidth(chips: [SearchFilterChip]) -> CGFloat {
        let chipFont = NSFont.systemFont(ofSize: 11, weight: .medium)
        let chipWidths = chips.reduce(CGFloat(0)) { sum, chip in
            let textWidth = (chip.name as NSString).size(
                withAttributes: [.font: chipFont]
            ).width
            return sum + min(textWidth, 110) + 44
        }
        let textWidth = searchTextWidth(hasChips: !chips.isEmpty)
        let clearWidth: CGFloat = searchText.isEmpty ? 0 : 18
        let childCount = chips.count + 2 + (searchText.isEmpty ? 0 : 1)
        let spacing = CGFloat(max(0, childCount - 1)) * 5
        return chipWidths + textWidth + clearWidth + 1 + spacing + 8
    }

    private func updateSearchText(_ newValue: String) {
        searchText = newValue
        isSuggestionListDismissed = false
        highlightedSuggestionIndex = 0
        let nextQuery = SearchFilterTokenParser.queryText(
            in: newValue,
            activeToken: trailingToken
        )
        store.updateSearchQuery(nextQuery)
    }

    private func clearSearchInput() {
        searchText = ""
        isSuggestionListDismissed = false
        highlightedSuggestionIndex = 0
        store.updateSearchQuery("")
    }

    @discardableResult
    private func moveSuggestionSelection(by delta: Int) -> Bool {
        let count = activeSuggestions.count
        guard count > 0 else { return false }
        highlightedSuggestionIndex = min(max(highlightedSuggestionIndex + delta, 0), count - 1)
        return true
    }

    @discardableResult
    private func commitHighlightedSuggestion() -> Bool {
        let suggestions = activeSuggestions
        guard !suggestions.isEmpty else { return false }
        let index = min(max(highlightedSuggestionIndex, 0), suggestions.count - 1)
        commit(suggestions[index])
        return true
    }

    private func commit(_ suggestion: SearchFilterSuggestion) {
        if let token = activeToken {
            let remaining = SearchFilterTokenParser.removingToken(token, from: searchText)
            finishCommit(suggestion, remainingText: remaining)
        } else if let word = activePlainWord {
            let remaining = SearchFilterTokenParser.removingPlainWord(word, from: searchText)
            finishCommit(suggestion, remainingText: remaining)
        }
    }

    private func finishCommit(
        _ suggestion: SearchFilterSuggestion,
        remainingText: String
    ) {
        searchText = remainingText
        isSuggestionListDismissed = false
        highlightedSuggestionIndex = 0
        store.updateSearchQuery(
            SearchFilterTokenParser.queryText(in: remainingText, activeToken: nil)
        )
        store.addSearchFilterValue(suggestion.value)
        focusSearchField()
    }

    private func focusSearchField() {
        Task {
            isSearchFocused = true
        }
    }

    private func endSearchFieldEditing() {
        isSearchFocused = false
        store.setSearchFieldFocused(false)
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
