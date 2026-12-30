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
            throw PutboardAccessError.inaccessiblePutboard(destinationID)
        }
        let moved = try store.moveRegisters(
            ids: ids, toPutboard: destinationID, at: date, accessible: accessiblePutboardIDs
        )
        finishMutation(Set(moved))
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
        finishMutation(try store.deleteRegisters(ids: ids, accessible: accessiblePutboardIDs))
    }

    private func finishMutation(_ changed: Set<UUID>) {
        guard !changed.isEmpty else { return }
        let previousIndex = activeRegisterSummaries.firstIndex { changed.contains($0.id) }
        let selectionRemoved = selectedRegisterID.map(changed.contains) ?? false
        storeDidMutate()
        reloadAfterRegisterMutation(previousIndex: previousIndex, selectionRemoved: selectionRemoved)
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

    /// Handles a Register or Putboard-tab drop onto a tab through the same
    /// access rules as programmatic moves. Inaccessible Register targets show a
    /// notice and reject without mutating; tab reorder remains allowed.
    @discardableResult
    func handleDrop(_ items: [PutDragPayload], onto boardID: UUID) -> Bool {
        guard let payload = items.first,
            let board = putboards.first(where: { $0.id == boardID })
        else {
            return false
        }
        switch payload.kind {
        case .register(let registerID):
            return dropRegisters([registerID], onto: board)
        case .registers(let registerIDs):
            return dropRegisters(registerIDs, onto: board)
        case .putboardTab(let draggedID):
            guard board.isCustom else { return false }
            movePutboardTab(id: draggedID, to: boardID)
            return true
        }
    }

    private func dropRegisters(_ ids: [UUID], onto board: PutboardSnapshot) -> Bool {
        guard !ids.isEmpty else { return false }
        guard isPutboardAccessible(board.id) else {
            showNotice("Unlock “\(board.name)” to move Registers.")
            return false
        }
        do {
            if ids.count == 1 {
                try moveRegister(id: ids[0], to: board.id)
            } else {
                try moveRegisters(ids: ids, to: board.id)
            }
            return true
        } catch let error as PutboardAccessError {
            showNotice(error.message)
            return false
        } catch {
            return false
        }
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
