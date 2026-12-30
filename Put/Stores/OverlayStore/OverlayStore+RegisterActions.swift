import Foundation

extension OverlayStore {
    func moveRegister(
        id: UUID,
        to destinationID: UUID,
        at date: Date = Date()
    ) throws {
        try moveRegisters(ids: [id], to: destinationID, at: date)
    }

    func moveRegisters(
        ids: [UUID],
        to destinationID: UUID,
        at date: Date = Date()
    ) throws {
        guard let store, !ids.isEmpty else { return }
        guard isPutboardAccessible(destinationID) else {
            showNotice("Unlock the Putboard to move Registers.")
            return
        }
        var movingIDs = Set<UUID>()
        var hasMissingID = false
        var seen = Set<UUID>()
        for id in ids where seen.insert(id).inserted {
            guard let source = try store.register(id: id) else {
                hasMissingID = true
                continue
            }
            if let sourceBoardID = source.putboardID {
                guard isPutboardAccessible(sourceBoardID) else { return }
                if sourceBoardID != destinationID {
                    movingIDs.insert(id)
                }
            } else {
                movingIDs.insert(id)
            }
        }
        if movingIDs.isEmpty, !hasMissingID {
            return
        }
        let previousIndex = movingIDs.compactMap { id in
            activeRegisterSummaries.firstIndex { $0.id == id }
        }.min()
        let selectionMoved = selectedRegisterID.map(movingIDs.contains) ?? false
        _ = try store.moveRegisters(
            ids: ids,
            toPutboard: destinationID,
            at: date
        )
        storeDidMutate()
        reloadAfterRegisterMutation(
            previousIndex: previousIndex,
            selectionRemoved: selectionMoved
        )
    }

    /// Moves every selected Register together in visible/selection order.
    func moveSelectedRegisters(
        to destinationID: UUID,
        at date: Date = Date()
    ) throws {
        let ids = orderedSelectedRegisterIDs
        guard !ids.isEmpty else { return }
        try moveRegisters(ids: ids, to: destinationID, at: date)
    }

    /// Moves a committed Register to the front of its current Putboard.
    func recordCommit(registerID: UUID, at date: Date = Date()) {
        guard let store else { return }
        _ = try? store.refreshEntryTime(id: registerID, at: date)
        storeDidMutate()
    }

    func deleteRegister(id: UUID, at date: Date = Date()) throws {
        try deleteRegisters(ids: [id], at: date)
    }

    /// Deletes every existing Register for `ids` in one atomic store operation.
    func deleteRegisters(ids: [UUID], at date: Date = Date()) throws {
        guard let store, !ids.isEmpty else { return }
        for id in ids {
            if let sourceBoardID = try store.register(id: id)?.putboardID,
                !isPutboardAccessible(sourceBoardID)
            {
                return
            }
        }
        let previousIndex = ids.compactMap { id in
            activeRegisterSummaries.firstIndex { $0.id == id }
        }.min()
        let selectionRemoved = selectedRegisterID.map(ids.contains) ?? false
        _ = try store.deleteRegisters(ids: ids)
        storeDidMutate()
        reloadAfterRegisterMutation(
            previousIndex: previousIndex,
            selectionRemoved: selectionRemoved
        )
    }

    /// Deletes every selected Register in one atomic store operation.
    func deleteSelectedRegisters() throws {
        let ids = orderedSelectedRegisterIDs
        guard !ids.isEmpty else { return }
        try deleteRegisters(ids: ids)
    }

    /// Preserves the existing single-selection API while deleting the whole selection.
    func deleteSelectedRegister() throws {
        try deleteSelectedRegisters()
    }

    private func reloadAfterRegisterMutation(
        previousIndex: Int?,
        selectionRemoved: Bool
    ) {
        dismissPreview()
        scheduleLazyReload(
            completion: .restoreSelection(
                previousIndex: previousIndex,
                selectionRemoved: selectionRemoved
            )
        )
    }
}
