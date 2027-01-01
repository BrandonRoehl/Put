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

    private let searchInset: CGFloat = 6
    private let menuInset: CGFloat = 14

    var body: some View {
        let chips = store.isSearchExpanded ? store.searchFilterChips : []
        let fieldLayout = SearchFieldLayout(text: searchText, chips: chips)
        let searchWidth =
            store.isSearchExpanded
            ? fieldLayout.width : OverlayIconButton.width
        let tabGap = RegisterBinTabLayout.outerSpacing
        return ZStack {
            RegisterBinTabStrip(
                store: store,
                leadingInset: searchInset + searchWidth + tabGap,
                trailingInset: menuInset + OverlayIconButton.width + tabGap
            ) { board in
                pendingDeletion = board
            }

            HStack {
                searchControls(chips: chips, layout: fieldLayout)
                Spacer()
            }
            // Match the first Register card's leading inset.
            .padding(.leading, searchInset)
            .zIndex(2)

            HStack {
                Spacer()
                menuButton
            }
            .padding(.trailing, menuInset)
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
    private func searchControls(
        chips: [SearchFilterChip],
        layout: SearchFieldLayout
    ) -> some View {
        HStack(spacing: 6) {
            if store.isSearchExpanded {
                searchField(chips: chips, layout: layout)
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
        let hadActiveToken = activeToken != nil
        isSuggestionListDismissed = true
        highlightedSuggestionIndex = 0
        if hadActiveToken {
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
                .frame(width: OverlayIconButton.width, height: 28)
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
                        .frame(width: OverlayIconButton.width, height: 28)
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
        .frame(width: OverlayIconButton.width, height: 28)
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.16),
            value: showsFilterInSearchField
        )
    }

    private func searchField(
        chips: [SearchFilterChip],
        layout: SearchFieldLayout
    ) -> some View {
        HStack(spacing: 0) {
            leadingSearchAccessory
            if !chips.isEmpty {
                SearchFilterChipStrip(chips: chips, layout: layout.chips, store: store) { chip in
                    store.removeSearchFilterValue(chip.value)
                    focusSearchField()
                }
                .padding(.trailing, SearchFieldLayout.spacing)
            }
            // Keep the AppKit editor outside the chip row when it switches between eager and lazy.
            SearchTokenTextField(
                text: Binding(
                    get: { searchText },
                    set: { updateSearchText($0) }
                ),
                isFocused: $isSearchFocused,
                placeholder: "Search",
                fontSize: SearchFieldLayout.fontSize,
                onDeleteBackwardWhenEmpty: {
                    guard let last = store.searchFilterChips.last else { return false }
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
            .frame(width: layout.editorWidth, height: 18)
            if !searchText.isEmpty {
                clearSearchButton
                    .padding(.leading, SearchFieldLayout.spacing)
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .padding(.trailing, SearchFieldLayout.trailingPadding)
        .frame(height: 30)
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
            value: layout.width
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

    private var clearSearchButton: some View {
        Button {
            clearSearchInput()
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(isClearHovered ? .primary : .secondary)
                .frame(width: SearchFieldLayout.clearButtonWidth, height: 18)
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

private struct SearchFieldLayout {
    static let fontSize: CGFloat = 13
    static let spacing: CGFloat = 5
    static let trailingPadding: CGFloat = 8
    static let clearButtonWidth: CGFloat = 18
    private static let maximumContentWidth: CGFloat = 310

    let editorWidth: CGFloat
    let chips: SearchFilterChipLayout
    let width: CGFloat

    init(text: String, chips: [SearchFilterChip]) {
        let clearWidth = text.isEmpty ? 0 : Self.clearButtonWidth + Self.spacing
        let chipSpacing = chips.isEmpty ? 0 : Self.spacing
        let fixedWidth = clearWidth + chipSpacing + Self.trailingPadding
        let minimumEditorWidth: CGFloat = chips.isEmpty ? 108 : 96
        let maximumEditorWidth = chips.isEmpty ? Self.maximumContentWidth - fixedWidth : 165
        let font = NSFont.systemFont(ofSize: Self.fontSize)
        let textWidth = (text as NSString).size(withAttributes: [.font: font]).width
        editorWidth = min(max(ceil(textWidth) + 10, minimumEditorWidth), maximumEditorWidth)
        self.chips = SearchFilterChipLayout(
            chips: chips,
            availableWidth: Self.maximumContentWidth - editorWidth - fixedWidth
        )
        width = OverlayIconButton.width + editorWidth + fixedWidth + self.chips.width
    }
}

/// Icon-only top bar button with hover feedback and an active state.
private struct OverlayIconButton: View {
    static let width: CGFloat = 28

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
                .frame(width: OverlayIconButton.width, height: 28)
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
