import SwiftUI

extension OverlayTopBar {
	var trailingToken: SearchFilterTokenInput? {
		SearchFilterTokenParser.trailingToken(in: searchText)
	}

	var activeToken: SearchFilterTokenInput? {
		guard !isSuggestionListDismissed else { return nil }
		return trailingToken
	}

	var activePlainWord: SearchFilterPlainWord? {
		guard !isSuggestionListDismissed else { return nil }
		return SearchFilterTokenParser.trailingPlainWord(in: searchText)
	}

	var activeSuggestions: [SearchFilterSuggestion] {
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

	var suggestionListPresented: Bool {
		store.isSearchExpanded && !activeSuggestions.isEmpty
	}

	var suggestionPopoverBinding: Binding<Bool> {
		Binding(
			get: { suggestionListPresented },
			set: { presented in
				if !presented, store.isSearchExpanded,
					!activeSuggestions.isEmpty
				{
					dismissSuggestionList()
				}
			}
		)
	}

	func dismissSuggestionList() {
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

	var filterButton: some View {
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
}
