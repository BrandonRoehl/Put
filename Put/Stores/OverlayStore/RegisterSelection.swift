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
    private(set) var selectedIDs: Set<UUID> = []
    private(set) var focusedID: UUID?
    private(set) var anchorID: UUID?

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

    /// Moves focus to a selected Register without collapsing the selection.
    mutating func focusPreservingSelection(_ id: UUID) {
        guard selectedIDs.contains(id) else {
            selectOnly(id)
            return
        }
        focusedID = id
        if anchorID == nil {
            anchorID = id
        }
    }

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
            } else if let visibleSelected = visibleIDs.first(where: selectedIDs.contains) {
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
        guard let targetIndex = visibleIDs.firstIndex(of: targetID) else { return }
        let anchor: UUID
        if let anchorID, selectedIDs.contains(anchorID), visibleIDs.contains(anchorID) {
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
        if let focusedID, let focusedIndex = visibleIDs.firstIndex(of: focusedID) {
            baseIndex = focusedIndex
        } else if let anchorID, let anchorIndex = visibleIDs.firstIndex(of: anchorID) {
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
        let currentIndex = focusedID.flatMap { visibleIDs.firstIndex(of: $0) } ?? 0
        let targetIndex = min(max(currentIndex + delta, 0), visibleIDs.count - 1)
        selectOnly(visibleIDs[targetIndex])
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
        } else if let firstSelected = orderedIDs.first(where: reconciled.contains) {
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
        if let next = visibleIDs[(index + 1)...].first(where: selectedIDs.contains) {
            return next
        }
        if let previous = visibleIDs[..<index].last(where: selectedIDs.contains) {
            return previous
        }
        return visibleIDs.first(where: selectedIDs.contains)
    }
}
