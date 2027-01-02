import SwiftUI

extension OverlayTopBar {
	@ViewBuilder
	func searchControls(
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
							Color.primary.opacity(
								isFocusSearchHovered ? 0.1 : 0
							),
							in: Circle()
						)
						.contentShape(Circle())
				}
				.buttonStyle(
					PressFeedbackButtonStyle(reduceMotion: reduceMotion)
				)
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
				SearchFilterChipStrip(
					chips: chips,
					layout: layout.chips,
					store: store
				) { chip in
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
}
