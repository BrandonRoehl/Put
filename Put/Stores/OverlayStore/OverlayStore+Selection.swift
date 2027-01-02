import Foundation

extension OverlayStore {
	var selectedRegisterID: UUID? {
		selection.focusedID
	}
	var focusedRegisterIndex: Int? {
		selectedRegisterID.flatMap { visibleRegisterIndices[$0] }
	}
	var selectedRegisterIDs: Set<UUID> {
		selection.selectedIDs
	}
	var selectionOrderingPassCount: Int {
		get { selectionOrderCache.orderingPassCount }
		set { selectionOrderCache.orderingPassCount = newValue }
	}

	var selectedRegisterIDsInVisibleOrder: [UUID] {
		// Read the source properties on cache hits so SwiftUI Observation still
		// tracks selection and visible-order changes.
		let currentSelection = selection
		_ = visibleRegisterSummaries
		if let cached = selectionOrderCache.cachedIDs {
			return cached
		}
		selectionOrderCache.orderingPassCount += 1
		let indices = visibleRegisterIndices
		var indexed: [(id: UUID, index: Int)] = []
		indexed.reserveCapacity(currentSelection.selectedIDs.count)
		for id in currentSelection.selectedIDs {
			if let index = indices[id] {
				indexed.append((id, index))
			}
		}
		indexed.sort { $0.index < $1.index }
		let ordered = indexed.map(\.id)
		selectionOrderCache.cachedIDs = ordered
		return ordered
	}

	func invalidateSelectionOrderCache() {
		selectionOrderCache.cachedIDs = nil
	}
	/// Every selected ID in deterministic order: visible order first, then any
	/// selected Registers hidden by Search or no longer in the visible summary.
	var orderedSelectedRegisterIDs: [UUID] {
		let visibleIDs = visibleRegisterIDs
		var ordered = selection.orderedSelectedIDs(in: visibleIDs)
		var seen = Set(ordered)
		for summary in activeRegisterSummaries
		where selectedRegisterIDs.contains(summary.id)
			&& !seen.contains(summary.id)
		{
			ordered.append(summary.id)
			seen.insert(summary.id)
		}
		let remaining =
			selectedRegisterIDs
			.subtracting(seen)
			.sorted { $0.uuidString < $1.uuidString }
		ordered.append(contentsOf: remaining)
		return ordered
	}

	func isRegisterSelected(_ registerID: UUID) -> Bool {
		selection.isSelected(registerID)
	}

	func isRegisterFocused(_ registerID: UUID) -> Bool {
		selection.isFocused(registerID)
	}

	func selectPrevious() {
		moveSelection(by: -1)
	}

	func selectNext() {
		moveSelection(by: 1)
	}

	func moveSelection(by delta: Int) {
		dismissPreview()
		guard !visibleRegisterIDs.isEmpty else {
			selection.clear()
			return
		}
		let target = min(
			max((focusedRegisterIndex ?? 0) + delta, 0),
			visibleRegisterIDs.count - 1
		)
		selection.selectOnly(visibleRegisterIDs[target])
	}

	func collapseSelectionToFocus() {
		selection.collapseToFocus()
	}

	func extendSelectionPrevious() {
		extendSelection(by: -1)
	}

	func extendSelectionNext() {
		extendSelection(by: 1)
	}

	func extendSelection(by delta: Int) {
		dismissPreview()
		selection.extendRange(
			by: delta,
			visibleIDs: visibleRegisterIDs
		)
	}

	func extendSelection(to registerID: UUID) {
		guard visibleRegisterSummaries.contains(where: { $0.id == registerID })
		else { return }
		dismissPreview()
		selection.extendRange(
			to: registerID,
			visibleIDs: visibleRegisterIDs
		)
	}

	func selectRegister(registerID: UUID) {
		guard visibleRegisterSummaries.contains(where: { $0.id == registerID })
		else { return }
		dismissPreview()
		selection.selectOnly(registerID)
	}

	func toggleSelection(registerID: UUID) {
		guard visibleRegisterSummaries.contains(where: { $0.id == registerID })
		else { return }
		dismissPreview()
		selection.toggle(
			registerID,
			visibleIDs: visibleRegisterIDs
		)
	}

	/// Applies context-menu targeting rules for the right-clicked card.
	@discardableResult
	func prepareContextMenu(for registerID: UUID)
		-> RegisterCardContextMenuTarget
	{
		let target = RegisterCardContextMenuTarget.resolve(
			registerID: registerID,
			selection: selection,
			visibleIDs: visibleRegisterIDs
		)
		if target.selection != selection {
			dismissPreview()
			selection = target.selection
		}
		return target
	}

	func contextMenuTarget(for registerID: UUID)
		-> RegisterCardContextMenuTarget
	{
		RegisterCardContextMenuTarget.resolve(
			registerID: registerID,
			selection: selection,
			visibleIDs: visibleRegisterIDs
		)
	}
}
