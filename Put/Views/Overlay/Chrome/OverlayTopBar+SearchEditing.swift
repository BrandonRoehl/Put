import SwiftUI

extension OverlayTopBar {
	var clearSearchButton: some View {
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

	func updateSearchText(_ newValue: String) {
		searchText = newValue
		isSuggestionListDismissed = false
		highlightedSuggestionIndex = 0
		let nextQuery = SearchFilterTokenParser.queryText(
			in: newValue,
			activeToken: trailingToken
		)
		store.updateSearchQuery(nextQuery)
	}

	func clearSearchInput() {
		searchText = ""
		isSuggestionListDismissed = false
		highlightedSuggestionIndex = 0
		store.updateSearchQuery("")
	}

	@discardableResult
	func moveSuggestionSelection(by delta: Int) -> Bool {
		let count = activeSuggestions.count
		guard count > 0 else { return false }
		highlightedSuggestionIndex = min(
			max(highlightedSuggestionIndex + delta, 0),
			count - 1
		)
		return true
	}

	@discardableResult
	func commitHighlightedSuggestion() -> Bool {
		let suggestions = activeSuggestions
		guard !suggestions.isEmpty else { return false }
		let index = min(
			max(highlightedSuggestionIndex, 0),
			suggestions.count - 1
		)
		commit(suggestions[index])
		return true
	}

	func commit(_ suggestion: SearchFilterSuggestion) {
		if let token = activeToken {
			let remaining = SearchFilterTokenParser.removingToken(
				token,
				from: searchText
			)
			finishCommit(suggestion, remainingText: remaining)
		} else if let word = activePlainWord {
			let remaining = SearchFilterTokenParser.removingPlainWord(
				word,
				from: searchText
			)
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
			SearchFilterTokenParser.queryText(
				in: remainingText,
				activeToken: nil
			)
		)
		store.addSearchFilterValue(suggestion.value)
		focusSearchField()
	}

	func focusSearchField() {
		Task {
			isSearchFocused = true
		}
	}

	func endSearchFieldEditing() {
		isSearchFocused = false
		store.setSearchFieldFocused(false)
	}
}
