import Foundation

extension OverlayStore {
    func moveRegister(
        id: UUID,
        to destinationID: UUID,
        at date: Date = Date()
    ) throws {
        guard let store else { return }
        guard isPutboardAccessible(destinationID) else {
            showNotice("Unlock the Putboard to move Registers.")
            return
        }
        if let sourceBoardID = try store.register(id: id)?.putboardID,
            !isPutboardAccessible(sourceBoardID)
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
        guard let store else { return }
        guard isPutboardAccessible(destinationID) else {
            showNotice("Unlock the Putboard to move Registers.")
            return
        }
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
        let selectionMoved = selectedRegisterID.map(ids.contains) ?? false
        _ = try store.moveRegisters(ids: ids, toPutboard: destinationID, at: date)
        storeDidMutate()
        reloadAfterRegisterMutation(
            previousIndex: previousIndex,
            selectionRemoved: selectionMoved
        )
    }

    /// Moves a committed Register to the front of its current Putboard.
    func recordCommit(registerID: UUID, at date: Date = Date()) {
        guard let store else { return }
        _ = try? store.refreshEntryTime(id: registerID, at: date)
        storeDidMutate()
    }

    func deleteRegister(id: UUID, at date: Date = Date()) throws {
        guard let store else { return }
        if let sourceBoardID = try store.register(id: id)?.putboardID,
            !isPutboardAccessible(sourceBoardID)
        {
            return
        }
        let previousIndex = activeRegisterSummaries.firstIndex { $0.id == id }
        let wasSelected = selectedRegisterID == id
        try store.deleteRegister(id: id)
        storeDidMutate()
        reloadAfterRegisterMutation(
            previousIndex: previousIndex,
            selectionRemoved: wasSelected
        )
    }

    func deleteSelectedRegister() throws {
        guard let selectedRegisterID else { return }
        try deleteRegister(id: selectedRegisterID)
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
