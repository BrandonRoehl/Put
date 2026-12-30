import Foundation

extension OverlayStore {
    func moveRegister(
        id: UUID,
        to destinationID: UUID,
        at date: Date = Date()
    ) throws {
        guard let store else { return }
        if destinationID == activePutboardID,
            activeRegisterSummaries.contains(where: { $0.id == id })
        {
            return
        }
        let previousIndex = activeRegisterSummaries.firstIndex { $0.id == id }
        let wasSelected = selectedRegisterID == id
        _ = try store.moveRegister(id: id, toPutboard: destinationID, at: date)
        storeDidMutate()
        reloadAfterRegisterMutation(
            previousIndex: previousIndex,
            selectionRemoved: wasSelected
        )
    }

    func moveRegisters(
        ids: [UUID],
        to destinationID: UUID,
        at date: Date = Date()
    ) throws {
        guard let store, !ids.isEmpty else { return }
        if destinationID == activePutboardID,
            ids.allSatisfy({ id in activeRegisterSummaries.contains { $0.id == id } })
        {
            return
        }
        let previousIndex = ids.compactMap { id in
            activeRegisterSummaries.firstIndex { $0.id == id }
        }.min()
        let selectionMoved = selectedRegisterID.map(ids.contains) ?? false
        _ = try store.moveRegisters(ids: ids, toPutboard: destinationID, at: date)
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
