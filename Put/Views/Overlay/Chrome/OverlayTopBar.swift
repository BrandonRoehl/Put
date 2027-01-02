import SwiftUI

/// Overlay top bar: search, RegisterBin tabs with `+`, and ellipsis menu on the right.
struct OverlayTopBar: View {
	let store: OverlayStore
	let onShowMenu: () -> Void

	@State private var pendingDeletion: RegisterBinSnapshot?
	@State var searchText = ""
	@State var isSuggestionListDismissed = false
	@State var highlightedSuggestionIndex = 0
	@State var isFilterPopoverPresented = false
	@State var isSearchFocused = false
	@State var isFilterButtonHovered = false
	@State var isFocusSearchHovered = false
	@State var isClearHovered = false
	@Environment(\.accessibilityReduceMotion) var reduceMotion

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

	private var menuButton: some View {
		OverlayIconButton(
			systemName: "ellipsis",
			label: "Put menu",
			iconSize: 14,
			action: onShowMenu
		)
	}
}
