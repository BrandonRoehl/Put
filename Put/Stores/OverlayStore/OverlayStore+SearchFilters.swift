import Foundation

extension OverlayStore {
	var searchFilters: SearchFilters { search.filters }
	var searchSourceApps: [SearchSourceAppOption] { search.sourceApps }

	var searchKindOptions: [RegisterKind] {
		RegisterKind.allCases
	}

	var searchSourceAppOptions: [SearchSourceAppOption] {
		searchSourceApps
	}

	var searchDateFilterOptions: [SearchDateFilter] {
		SearchDateFilter.allCases
	}

	/// Accessible RegisterBins in RegisterBin order for the Search filter popover.
	var searchableRegisterBins: [RegisterBinSnapshot] {
		accessibleRegisterBins
	}

	var selectedSearchRegisterBins: [RegisterBinSnapshot] {
		let selected = normalizedSearchRegisterBinIDs(
			searchFilters.registerBinIDs
		)
		return accessibleRegisterBins.filter { selected.contains($0.id) }
	}

	var hasActiveSearchFilters: Bool {
		!searchFilters.isDefault(activeRegisterBinID: activeRegisterBinID)
	}

	var activeSearchFilterCount: Int {
		searchFilters.activeFilterCount(
			activeRegisterBinID: activeRegisterBinID
		)
	}

	var selectedSearchRegisterBinCount: Int {
		normalizedSearchRegisterBinIDs(searchFilters.registerBinIDs).count
	}

	/// VoiceOver summary of every active filter group for the filter button.
	var searchFilterAccessibilitySummary: String {
		var parts: [String] = []
		let registerBinCount = selectedSearchRegisterBinCount
		parts.append(
			registerBinCount == 1 ? "1 Bin" : "\(registerBinCount) Bins"
		)
		if !searchFilters.kinds.isEmpty {
			let names = RegisterKind.allCases
				.filter { searchFilters.kinds.contains($0) }
				.map(\.displayName)
			parts.append("Kinds: \(names.joined(separator: ", "))")
		}
		if !searchFilters.sourceAppFilterIDs.isEmpty {
			let count = searchFilters.sourceAppFilterIDs.count
			parts.append(count == 1 ? "1 Source app" : "\(count) Source apps")
		}
		if searchFilters.dateFilter != .any {
			parts.append("Captured: \(searchFilters.dateFilter.displayName)")
		}
		return parts.joined(separator: ", ")
	}

	func isSearchRegisterBinSelected(_ id: UUID) -> Bool {
		normalizedSearchRegisterBinIDs(searchFilters.registerBinIDs).contains(
			id
		)
	}

	func isSearchKindSelected(_ kind: RegisterKind) -> Bool {
		searchFilters.kinds.contains(kind)
	}

	func isSearchSourceAppSelected(_ id: SourceAppFilterID) -> Bool {
		searchFilters.sourceAppFilterIDs.contains(id)
	}

	/// Inline chips for the Search field, derived from the active Search filters.
	/// Bins show only when the Bin scope differs from the active-Bin default.
	var searchFilterChips: [SearchFilterChip] {
		var chips: [SearchFilterChip] = []
		let defaultBins = Set(searchScope.selected([]))
		let selectedBins = normalizedSearchRegisterBinIDs(
			searchFilters.registerBinIDs
		)
		if selectedBins != defaultBins {
			for board in selectedSearchRegisterBins {
				chips.append(
					SearchFilterChip(value: .bin(board.id), name: board.name)
				)
			}
		}
		for kind in RegisterKind.allCases
		where searchFilters.kinds.contains(kind) {
			chips.append(
				SearchFilterChip(value: .kind(kind), name: kind.displayName)
			)
		}
		for id in orderedSelectedSourceAppIDs() {
			chips.append(
				SearchFilterChip(
					value: .app(id),
					name: searchSourceAppDisplayName(for: id)
				)
			)
		}
		return chips
	}

	func addSearchFilterValue(_ value: SearchFilterValue) {
		switch value {
		case .app(let id):
			setSearchSourceAppSelected(id, true)
		case .kind(let kind):
			setSearchKindSelected(kind, true)
		case .bin(let id):
			addInlineRegisterBinFilter(id)
		}
	}

	func removeSearchFilterValue(_ value: SearchFilterValue) {
		switch value {
		case .app(let id):
			setSearchSourceAppSelected(id, false)
		case .kind(let kind):
			setSearchKindSelected(kind, false)
		case .bin(let id):
			removeInlineRegisterBinFilter(id)
		}
	}

	/// Inline Bin filters replace the implicit active-Bin default so the results
	/// are scoped to the chosen Bin only. Explicit multi-Bin selection still adds.
	private func addInlineRegisterBinFilter(_ id: UUID) {
		let accessible = accessibleRegisterBins
		guard accessible.contains(where: { $0.id == id }) else { return }
		let defaults = Set(searchScope.selected([]))
		let current = normalizedSearchRegisterBinIDs(
			searchFilters.registerBinIDs
		)
		if current == defaults, !current.contains(id) {
			var updated = searchFilters
			updated.registerBinIDs = [id]
			updateSearchFilters(updated)
			return
		}
		setSearchRegisterBinSelected(id, true)
	}

	/// Removing the last explicit inline Bin filter returns to the active default.
	private func removeInlineRegisterBinFilter(_ id: UUID) {
		let defaults = Set(searchScope.selected([]))
		let current = normalizedSearchRegisterBinIDs(
			searchFilters.registerBinIDs
		)
		if current == [id], defaults != [id] {
			var updated = searchFilters
			updated.registerBinIDs = defaults
			updateSearchFilters(updated)
			return
		}
		setSearchRegisterBinSelected(id, false)
	}

	func searchSourceAppDisplayName(for id: SourceAppFilterID) -> String {
		if let name = search.knownSourceAppNames[id] {
			return name
		}
		if let option = searchSourceAppOptions.first(where: { $0.id == id }) {
			return option.displayName
		}
		return id.fallbackDisplayName ?? id.bundleIdentifier ?? id.rawValue
	}

	private func orderedSelectedSourceAppIDs() -> [SourceAppFilterID] {
		let selected = searchFilters.sourceAppFilterIDs
		guard !selected.isEmpty else { return [] }
		let ordered = searchSourceAppOptions.map(\.id).filter(selected.contains)
		let remaining = selected.subtracting(ordered).sorted {
			$0.rawValue < $1.rawValue
		}
		return ordered + remaining
	}

	func isSearchDateFilterSelected(_ filter: SearchDateFilter) -> Bool {
		searchFilters.dateFilter == filter
	}
}
