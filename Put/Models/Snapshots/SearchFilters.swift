import Foundation

/// Session-scoped Search filter values. Putboard scope is never empty; resetting
/// restores the active Putboard. Future filter groups extend this value type so
/// matching and reset behavior stay pure and testable.
nonisolated struct SearchFilters: Equatable, Sendable {
    var putboardIDs: Set<UUID>

    init(putboardIDs: Set<UUID>) {
        self.putboardIDs = putboardIDs
    }

    init(activePutboardID: UUID) {
        self.putboardIDs = [activePutboardID]
    }

    var selectedPutboardCount: Int {
        putboardIDs.count
    }

    func isDefault(activePutboardID: UUID) -> Bool {
        putboardIDs == [activePutboardID]
    }

    mutating func reset(activePutboardID: UUID) {
        putboardIDs = [activePutboardID]
    }

    /// Toggles one Putboard while keeping at least one Putboard selected.
    mutating func togglePutboard(_ id: UUID) {
        if putboardIDs.contains(id) {
            guard putboardIDs.count > 1 else { return }
            putboardIDs.remove(id)
        } else {
            putboardIDs.insert(id)
        }
    }

    /// Applies an explicit checkbox value while keeping at least one Putboard selected.
    mutating func setPutboard(_ id: UUID, selected: Bool) {
        if selected {
            putboardIDs.insert(id)
        } else if putboardIDs.contains(id) {
            guard putboardIDs.count > 1 else { return }
            putboardIDs.remove(id)
        }
    }

    /// Removes Putboards that are not accessible and restores the active Putboard
    /// when the selection would otherwise become empty.
    mutating func normalize(
        accessiblePutboardIDs: Set<UUID>,
        activePutboardID: UUID
    ) {
        putboardIDs.formIntersection(accessiblePutboardIDs)
        if putboardIDs.isEmpty, accessiblePutboardIDs.contains(activePutboardID) {
            putboardIDs = [activePutboardID]
        }
    }
}
