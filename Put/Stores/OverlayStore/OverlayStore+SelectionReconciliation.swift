import Foundation

extension OverlayStore {
	func selectNeighbor(around index: Int?) {
		let activeIDs = activeRegisterSummaries.map(\.id)
		guard let targetID = neighborID(around: index, activeIDs: activeIDs)
		else {
			selectOnly(nil)
			return
		}
		let activeSet = Set(activeIDs)
		let retained = selectedRegisterIDs.intersection(activeSet)
		var reconciled = retained
		reconciled.insert(targetID)
		applySelectionReconciliation(
			reconciled,
			focusedID: targetID,
			activeIDs: activeIDs
		)
	}

	func restoreSelection(
		afterMutatingAt previousIndex: Int?,
		selectionRemoved: Bool
	) {
		let activeIDs = activeRegisterSummaries.map(\.id)
		let activeSet = Set(activeIDs)
		let retained = selectedRegisterIDs.intersection(activeSet)
		let currentFocus = selectedRegisterID
		if !selectionRemoved, let currentFocus, activeSet.contains(currentFocus)
		{
			var reconciled = retained
			reconciled.insert(currentFocus)
			applySelectionReconciliation(
				reconciled,
				focusedID: currentFocus,
				activeIDs: activeIDs
			)
			return
		}
		if selectionRemoved || currentFocus != nil {
			guard
				let neighborID = neighborID(
					around: previousIndex,
					activeIDs: activeIDs
				)
			else {
				selectOnly(nil)
				return
			}
			var reconciled = retained
			reconciled.insert(neighborID)
			applySelectionReconciliation(
				reconciled,
				focusedID: neighborID,
				activeIDs: activeIDs
			)
			return
		}
		selectOnly(visibleRegisterSummaries.first?.id)
	}

	func reconcileSelectionAfterReload(
		previousSelection: UUID?,
		previousSelectedIDs: Set<UUID>,
		previousActiveIndex: Int?,
		hadSearchCriteria: Bool
	) {
		let activeIDs = activeRegisterSummaries.map(\.id)
		let activeSet = Set(activeIDs)
		let retained = previousSelectedIDs.intersection(activeSet)
		if let previousSelection, activeSet.contains(previousSelection) {
			var reconciled = retained
			reconciled.insert(previousSelection)
			applySelectionReconciliation(
				reconciled,
				focusedID: previousSelection,
				activeIDs: activeIDs
			)
			return
		}
		let fallbackID: UUID?
		if previousSelection != nil && hadSearchCriteria {
			fallbackID = neighborID(
				around: previousActiveIndex,
				activeIDs: activeIDs
			)
		} else {
			fallbackID = visibleRegisterSummaries.first?.id
		}
		if retained.isEmpty {
			selectOnly(fallbackID)
			return
		}
		if let fallbackID {
			var reconciled = retained
			reconciled.insert(fallbackID)
			applySelectionReconciliation(
				reconciled,
				focusedID: fallbackID,
				activeIDs: activeIDs
			)
		} else {
			applySelectionReconciliation(
				retained,
				focusedID: nil,
				activeIDs: activeIDs
			)
		}
	}

	private func neighborID(around index: Int?, activeIDs: [UUID]) -> UUID? {
		guard !activeIDs.isEmpty else { return nil }
		let target = min(max(index ?? 0, 0), activeIDs.count - 1)
		return activeIDs[target]
	}

	private func applySelectionReconciliation(
		_ selectedIDs: Set<UUID>,
		focusedID: UUID?,
		activeIDs: [UUID]
	) {
		let previousFocus = selectedRegisterID
		selection.reconcile(
			selectedIDs: selectedIDs,
			focusedID: focusedID,
			orderedIDs: activeIDs
		)
		if previousFocus != selection.focusedID,
			previewRegisterID != selection.focusedID
		{
			dismissPreview()
		}
	}
}
