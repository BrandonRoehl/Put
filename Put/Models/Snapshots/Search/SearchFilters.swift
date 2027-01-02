import Foundation

/// Session-scoped Search filter values. RegisterBin scope is never empty; resetting
/// restores the active RegisterBin and clears every other filter group.
nonisolated struct SearchFilters: Equatable, Sendable {
	var registerBinIDs: Set<UUID>
	/// Empty means all kinds.
	var kinds: Set<RegisterKind>
	/// Empty means all Source apps.
	var sourceAppFilterIDs: Set<SourceAppFilterID>
	var dateFilter: SearchDateFilter

	init(
		registerBinIDs: Set<UUID>,
		kinds: Set<RegisterKind> = [],
		sourceAppFilterIDs: Set<SourceAppFilterID> = [],
		dateFilter: SearchDateFilter = .any
	) {
		self.registerBinIDs = registerBinIDs
		self.kinds = kinds
		self.sourceAppFilterIDs = sourceAppFilterIDs
		self.dateFilter = dateFilter
	}

	init(
		activeRegisterBinID: UUID,
		kinds: Set<RegisterKind> = [],
		sourceAppFilterIDs: Set<SourceAppFilterID> = [],
		dateFilter: SearchDateFilter = .any
	) {
		self.init(
			registerBinIDs: [activeRegisterBinID],
			kinds: kinds,
			sourceAppFilterIDs: sourceAppFilterIDs,
			dateFilter: dateFilter
		)
	}

	var selectedRegisterBinCount: Int {
		registerBinIDs.count
	}

	var hasKindFilters: Bool {
		!kinds.isEmpty
	}

	var hasSourceAppFilters: Bool {
		!sourceAppFilterIDs.isEmpty
	}

	var hasDateFilter: Bool {
		dateFilter != .any
	}

	/// Whether any filter group besides the active RegisterBin default is active.
	var hasAdditionalFilters: Bool {
		hasKindFilters || hasSourceAppFilters || hasDateFilter
	}

	func isDefault(activeRegisterBinID: UUID) -> Bool {
		registerBinIDs == [activeRegisterBinID] && !hasAdditionalFilters
	}

	/// Number of active filter values for the filter-button indicator/count.
	/// A changed RegisterBin scope counts each selected Bin; every selected kind,
	/// Source app, and non-default capture date counts as one.
	func activeFilterCount(activeRegisterBinID: UUID) -> Int {
		var count = 0
		if registerBinIDs != [activeRegisterBinID] {
			count += registerBinIDs.count
		}
		count += kinds.count
		count += sourceAppFilterIDs.count
		if hasDateFilter {
			count += 1
		}
		return count
	}

	mutating func reset(activeRegisterBinID: UUID) {
		registerBinIDs = [activeRegisterBinID]
		kinds = []
		sourceAppFilterIDs = []
		dateFilter = .any
	}

	/// Toggles one RegisterBin while keeping at least one RegisterBin selected.
	mutating func toggleRegisterBin(_ id: UUID) {
		if registerBinIDs.contains(id) {
			guard registerBinIDs.count > 1 else { return }
			registerBinIDs.remove(id)
		} else {
			registerBinIDs.insert(id)
		}
	}

	/// Applies an explicit checkbox value while keeping at least one RegisterBin selected.
	mutating func setRegisterBin(_ id: UUID, selected: Bool) {
		if selected {
			registerBinIDs.insert(id)
		} else if registerBinIDs.contains(id) {
			guard registerBinIDs.count > 1 else { return }
			registerBinIDs.remove(id)
		}
	}

	mutating func toggleKind(_ kind: RegisterKind) {
		if kinds.contains(kind) {
			kinds.remove(kind)
		} else {
			kinds.insert(kind)
		}
	}

	mutating func setKind(_ kind: RegisterKind, selected: Bool) {
		if selected {
			kinds.insert(kind)
		} else {
			kinds.remove(kind)
		}
	}

	mutating func toggleSourceApp(_ id: SourceAppFilterID) {
		if sourceAppFilterIDs.contains(id) {
			sourceAppFilterIDs.remove(id)
		} else {
			sourceAppFilterIDs.insert(id)
		}
	}

	mutating func setSourceApp(_ id: SourceAppFilterID, selected: Bool) {
		if selected {
			sourceAppFilterIDs.insert(id)
		} else {
			sourceAppFilterIDs.remove(id)
		}
	}

	mutating func setDateFilter(_ filter: SearchDateFilter) {
		dateFilter = filter
	}

	/// Removes RegisterBins that are not accessible and restores the active RegisterBin
	/// when the selection would otherwise become empty.
	mutating func normalize(
		accessibleRegisterBinIDs: Set<UUID>,
		activeRegisterBinID: UUID
	) {
		registerBinIDs.formIntersection(accessibleRegisterBinIDs)
		if registerBinIDs.isEmpty,
			accessibleRegisterBinIDs.contains(activeRegisterBinID)
		{
			registerBinIDs = [activeRegisterBinID]
		}
	}
}
