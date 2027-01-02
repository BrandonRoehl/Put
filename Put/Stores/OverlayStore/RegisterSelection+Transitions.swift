import Foundation

nonisolated extension RegisterSelection {
	mutating func toggle(_ id: UUID, visibleIDs: [UUID]) {
		if selectedIDs.contains(id) {
			selectedIDs.remove(id)
			if focusedID == id {
				focusedID = replacementFocus(
					afterRemoving: id,
					visibleIDs: visibleIDs,
					selectedIDs: selectedIDs
				)
			}
			if let focusedID, selectedIDs.contains(focusedID) {
				self.focusedID = focusedID
			} else if let visibleSelected = visibleIDs.first(
				where: selectedIDs.contains
			) {
				focusedID = visibleSelected
				selectedIDs.insert(visibleSelected)
			} else {
				clear()
				return
			}
			if let anchorID, selectedIDs.contains(anchorID) {
				self.anchorID = anchorID
			} else {
				anchorID = focusedID
			}
		} else {
			selectedIDs.insert(id)
			focusedID = id
			anchorID = id
		}
	}

	mutating func extendRange(to targetID: UUID, visibleIDs: [UUID]) {
		guard let targetIndex = visibleIDs.firstIndex(of: targetID) else {
			return
		}
		let anchor: UUID
		if let anchorID, selectedIDs.contains(anchorID),
			visibleIDs.contains(anchorID)
		{
			anchor = anchorID
		} else if let focusedID, visibleIDs.contains(focusedID) {
			anchor = focusedID
		} else {
			anchor = targetID
		}
		let anchorIndex = visibleIDs.firstIndex(of: anchor) ?? targetIndex
		let lower = min(anchorIndex, targetIndex)
		let upper = max(anchorIndex, targetIndex)
		selectedIDs = Set(visibleIDs[lower...upper])
		focusedID = targetID
		anchorID = anchor
	}

	mutating func extendRange(by delta: Int, visibleIDs: [UUID]) {
		guard !visibleIDs.isEmpty else {
			clear()
			return
		}
		let baseIndex: Int
		if let focusedID,
			let focusedIndex = visibleIDs.firstIndex(of: focusedID)
		{
			baseIndex = focusedIndex
		} else if let anchorID,
			let anchorIndex = visibleIDs.firstIndex(of: anchorID)
		{
			baseIndex = anchorIndex
		} else {
			baseIndex = 0
		}
		let targetIndex = min(max(baseIndex + delta, 0), visibleIDs.count - 1)
		extendRange(to: visibleIDs[targetIndex], visibleIDs: visibleIDs)
	}

	mutating func moveFocus(by delta: Int, visibleIDs: [UUID]) {
		guard !visibleIDs.isEmpty else {
			clear()
			return
		}
		let currentIndex =
			focusedID.flatMap { visibleIDs.firstIndex(of: $0) } ?? 0
		let targetIndex = min(
			max(currentIndex + delta, 0),
			visibleIDs.count - 1
		)
		selectOnly(visibleIDs[targetIndex])
	}

	/// Reconciles existing selection members and focus against the active order.
	mutating func reconcile(
		selectedIDs: Set<UUID>,
		focusedID: UUID?,
		orderedIDs: [UUID]
	) {
		let allowed = Set(orderedIDs)
		var reconciled = selectedIDs.intersection(allowed)
		var focus = focusedID.flatMap { allowed.contains($0) ? $0 : nil }
		if let focus {
			reconciled.insert(focus)
		} else if let firstSelected = orderedIDs.first(
			where: reconciled.contains
		) {
			focus = firstSelected
		} else {
			reconciled = []
		}
		let previousAnchor = anchorID
		self.selectedIDs = reconciled
		self.focusedID = focus
		if let previousAnchor, reconciled.contains(previousAnchor) {
			anchorID = previousAnchor
		} else {
			anchorID = focus
		}
	}

	private func replacementFocus(
		afterRemoving id: UUID,
		visibleIDs: [UUID],
		selectedIDs: Set<UUID>
	) -> UUID? {
		guard let index = visibleIDs.firstIndex(of: id) else {
			return visibleIDs.first(where: selectedIDs.contains)
		}
		if let next = visibleIDs[(index + 1)...].first(
			where: selectedIDs.contains
		) {
			return next
		}
		if let previous = visibleIDs[..<index].last(where: selectedIDs.contains)
		{
			return previous
		}
		return visibleIDs.first(where: selectedIDs.contains)
	}
}
