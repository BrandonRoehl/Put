import Foundation

/// Pure selection transition state for the RegisterBin overlay's Register cards.
///
/// Invariants:
/// - A non-empty selection always has a focused Register, and the focused ID is
///   always a member of `selectedIDs`.
/// - An empty selection has no focused ID.
/// - `anchorID`, when present, is always a selected Register and marks the fixed
///   end of a Shift-selected range.
nonisolated struct RegisterSelection: Equatable, Sendable {
	var selectedIDs: Set<UUID> = []
	var focusedID: UUID?
	var anchorID: UUID?

	static let empty = RegisterSelection()

	init(
		selectedIDs: Set<UUID> = [],
		focusedID: UUID? = nil,
		anchorID: UUID? = nil
	) {
		let focus: UUID?
		if let focusedID, selectedIDs.contains(focusedID) {
			focus = focusedID
		} else {
			focus = selectedIDs.min { $0.uuidString < $1.uuidString }
		}
		guard let focus else {
			self.selectedIDs = []
			self.focusedID = nil
			self.anchorID = nil
			return
		}
		var ids = selectedIDs
		ids.insert(focus)
		self.selectedIDs = ids
		self.focusedID = focus
		if let anchorID, ids.contains(anchorID) {
			self.anchorID = anchorID
		} else {
			self.anchorID = focus
		}
	}

	var isEmpty: Bool {
		selectedIDs.isEmpty
	}

	func isSelected(_ id: UUID) -> Bool {
		selectedIDs.contains(id)
	}

	func isFocused(_ id: UUID) -> Bool {
		focusedID == id
	}

	/// Selected IDs in the user-visible order supplied by the caller.
	func orderedSelectedIDs(in orderedIDs: [UUID]) -> [UUID] {
		orderedIDs.filter { selectedIDs.contains($0) }
	}

	mutating func clear() {
		selectedIDs = []
		focusedID = nil
		anchorID = nil
	}

	mutating func selectOnly(_ id: UUID?) {
		guard let id else {
			clear()
			return
		}
		selectedIDs = [id]
		focusedID = id
		anchorID = id
	}

	/// Resets multi-selection to the focused Register while preserving focus.
	mutating func collapseToFocus() {
		guard let focusedID, selectedIDs.contains(focusedID) else {
			clear()
			return
		}
		selectedIDs = [focusedID]
		anchorID = focusedID
	}
}
