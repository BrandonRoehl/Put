import Foundation

extension OverlayStore {
	var searchScope: OverlaySearch.Scope {
		.init(
			active: activeRegisterBinID,
			accessible: accessibleRegisterBins.map(\.id)
		)
	}

	// MARK: - Search scope and filters

	func defaultSearchRegisterBinIDs() -> Set<UUID> {
		normalizedSearchRegisterBinIDs([])
	}

	func normalizedSearchRegisterBinIDs(_ ids: Set<UUID>) -> Set<UUID> {
		Set(searchScope.selected(ids))
	}

	func summaryRegisterBinIDs(for query: String) -> [UUID] {
		searchScope.results(for: query, filters: searchFilters)
	}

	func updateSearchFilters(_ proposed: SearchFilters) {
		let next = search.normalized(proposed, in: searchScope)
		guard next != searchFilters else { return }
		let previousScope = sourceAppScopeRegisterBinIDs()
		dismissPreview()
		if !hasSearchCriteria {
			searchSelectionBeforeSearch = selectedRegisterID
		}
		search.filters = next
		searchSessionDidMutate = true
		if sourceAppScopeRegisterBinIDs() != previousScope, isSearchExpanded {
			scheduleSearchSourceAppsLoad()
		}
		scheduleLazySummaryLoad(completion: .selectFirstVisibleAndScrollToStart)
	}

	/// Re-queries the shared accessible-RegisterBin seam after lock/session state
	/// changes so filters and results never retain an inaccessible RegisterBin.
	func refreshAccessibleRegisterBins() {
		normalizeSearchFiltersAfterRegisterBinChange(
			reloadWhenScopeUnchanged: true
		)
	}

	func normalizeSearchFiltersAfterRegisterBinChange(
		reloadWhenScopeUnchanged: Bool = false
	) {
		let accessibleIDs = accessibleRegisterBinIDs
		let lostDisplayedAccess = displayedScope.contains {
			!accessibleIDs.contains($0)
		}
		if lostDisplayedAccess {
			clearLazyRegisterData()
			selectOnly(nil)
		}
		search.invalidate()
		let next = search.normalized(searchFilters, in: searchScope)
		guard
			next != searchFilters || reloadWhenScopeUnchanged
				|| lostDisplayedAccess
		else { return }
		let hadSearchCriteria = hasSearchCriteria
		search.filters = next
		if isPresented,
			hadSearchCriteria || hasSearchCriteria || lostDisplayedAccess
		{
			scheduleLazySummaryLoad(
				completion: .selectFirstVisibleAndScrollToStart
			)
		}
		if isSearchExpanded { scheduleSearchSourceAppsLoad() }
	}

	func sourceAppScopeRegisterBinIDs() -> [UUID] {
		searchScope.selected(searchFilters.registerBinIDs)
	}

	func scheduleSearchSourceAppsLoad() {
		search.loadChoices(scope: sourceAppScopeRegisterBinIDs()) {
			[weak self] in
			self?.sourceAppScopeRegisterBinIDs() ?? []
		}
	}
}
