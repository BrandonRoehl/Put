import Foundation

extension OverlayStore {
	/// Whether the current visible Search results come from more than one RegisterBin.
	var searchResultsSpanMultipleRegisterBins: Bool {
		if visibleRegisterBinOwners.count > 1 { return true }
		let loadedOwners = Set(
			loadedRegisters.values.compactMap(\.snapshot.registerBinID)
		)
		return visibleRegisterBinOwners.union(loadedOwners).count > 1
	}

	/// Card context input for a visible Search result; nil for single-RegisterBin results.
	func registerBinContext(for summary: RegisterSummary)
		-> RegisterCardRegisterBinContext?
	{
		guard searchResultsSpanMultipleRegisterBins else { return nil }
		guard
			let registerBinID = summary.registerBinID
				?? loadedRegisters[summary.id]?.snapshot.registerBinID,
			let board = accessibleRegisterBins.first(where: {
				$0.id == registerBinID
			})
		else {
			return nil
		}
		return RegisterCardRegisterBinContext(
			registerBinID: board.id,
			name: board.name,
			colorName: board.colorName
		)
	}

	func registerBinContext(forRegisterID id: UUID)
		-> RegisterCardRegisterBinContext?
	{
		guard let index = visibleRegisterIndices[id] else { return nil }
		return registerBinContext(for: visibleRegisterSummaries[index])
	}

	var searchQuery: String {
		get { search.query }
		set { updateSearchQuery(newValue) }
	}

	var hasSearchCriteria: Bool {
		!search.query.isEmpty || hasActiveSearchFilters
	}

	func toggleSearch() {
		if isSearchExpanded {
			collapseSearch()
		} else {
			expandSearch()
		}
	}

	func expandSearch(seedText: String = "") {
		dismissPreview()
		isSearchExpanded = true
		isSearchFieldFocused = true
		searchSelectionBeforeSearch = selectedRegisterID
		searchSessionDidMutate = false
		var needsSummaryLoad = false
		let defaultFilters = SearchFilters(
			registerBinIDs: defaultSearchRegisterBinIDs()
		)
		if searchFilters != defaultFilters {
			search.filters = defaultFilters
			needsSummaryLoad = true
		}
		if !seedText.isEmpty {
			search.query = seedText
			searchSeedText = seedText
			searchSeedToken += 1
			searchSessionDidMutate = true
			needsSummaryLoad = true
		}
		if needsSummaryLoad {
			scheduleLazySummaryLoad(
				completion: .selectFirstVisibleAndScrollToStart
			)
		}
		scheduleSearchSourceAppsLoad()
	}

	func collapseSearch() {
		dismissPreview()
		pendingSearchTypedText = ""
		isSearchExpanded = false
		isSearchFieldFocused = false
		selection.collapseToFocus()
		filterPopoverWindowNumber = nil
		let previousSelection = searchSelectionBeforeSearch
		let shouldReload = searchSessionDidMutate || hasSearchCriteria
		search.reset(in: searchScope)
		searchSeedText = ""
		searchSelectionBeforeSearch = nil
		searchSessionDidMutate = false
		searchResetToken += 1
		if shouldReload {
			scheduleLazySummaryLoad(
				completion: .restoreSearchSelection(previous: previousSelection)
			)
		} else {
			scrollToSelectionToken += 1
		}
	}

	func updateSearchQuery(_ newValue: String) {
		guard newValue != search.query else { return }
		dismissPreview()
		selection.collapseToFocus()
		if !hasSearchCriteria && !newValue.isEmpty {
			searchSelectionBeforeSearch = selectedRegisterID
		}
		search.query = newValue
		searchSessionDidMutate = true
		scheduleLazySummaryLoad(completion: .selectFirstVisibleAndScrollToStart)
	}

	func setSearchRegisterBinSelected(_ id: UUID, _ selected: Bool) {
		let accessible = accessibleRegisterBins
		guard accessible.contains(where: { $0.id == id }) else { return }
		var updated = searchFilters
		updated.registerBinIDs.formIntersection(Set(accessible.map(\.id)))
		updated.setRegisterBin(id, selected: selected)
		updateSearchFilters(updated)
	}

	func toggleSearchRegisterBin(id: UUID) {
		let accessible = accessibleRegisterBins
		guard accessible.contains(where: { $0.id == id }) else { return }
		var updated = searchFilters
		updated.registerBinIDs.formIntersection(Set(accessible.map(\.id)))
		updated.toggleRegisterBin(id)
		updateSearchFilters(updated)
	}

	func setSearchKindSelected(_ kind: RegisterKind, _ selected: Bool) {
		var updated = searchFilters
		updated.setKind(kind, selected: selected)
		updateSearchFilters(updated)
	}

	func toggleSearchKind(_ kind: RegisterKind) {
		var updated = searchFilters
		updated.toggleKind(kind)
		updateSearchFilters(updated)
	}

	func setSearchSourceAppSelected(_ id: SourceAppFilterID, _ selected: Bool) {
		var updated = searchFilters
		updated.setSourceApp(id, selected: selected)
		updateSearchFilters(updated)
	}

	func toggleSearchSourceApp(_ id: SourceAppFilterID) {
		var updated = searchFilters
		updated.toggleSourceApp(id)
		updateSearchFilters(updated)
	}

	func setSearchDateFilter(_ filter: SearchDateFilter) {
		var updated = searchFilters
		updated.setDateFilter(filter)
		updateSearchFilters(updated)
	}

	func updateSearchDateFilter(_ filter: SearchDateFilter) {
		setSearchDateFilter(filter)
	}

	func resetSearchFilters() {
		updateSearchFilters(
			SearchFilters(registerBinIDs: defaultSearchRegisterBinIDs())
		)
	}

	func setSearchFieldFocused(_ focused: Bool) {
		isSearchFieldFocused = focused
	}

	func requestSearchFieldFocus() {
		searchFocusToken += 1
	}

	func queueSearchTypedText(_ text: String) {
		pendingSearchTypedText += text
		searchTypedTextToken += 1
	}

	func takePendingSearchTypedText() -> String {
		let text = pendingSearchTypedText
		pendingSearchTypedText = ""
		return text
	}
}
