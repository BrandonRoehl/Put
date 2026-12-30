import Foundation

extension OverlayStore {
    func moveRegister(
        id: UUID,
        to destinationID: UUID,
        at date: Date = Date()
    ) throws {
        guard let store else { return }
        let previousIndex = activeRegisterSummaries.firstIndex { $0.id == id }
        let wasSelected = selectedRegisterID == id
        _ = try store.moveRegister(id: id, toPutboard: destinationID, at: date)
        storeDidMutate()
        if usesLazyLoading {
            scheduleLazyReload(
                completion: .restoreSelection(
                    previousIndex: previousIndex,
                    selectionRemoved: wasSelected
                )
            )
            return
        }
        loadRegisters()
        restoreSelection(afterMutatingAt: previousIndex, selectionRemoved: wasSelected)
    }

    func moveRegisters(
        ids: [UUID],
        to destinationID: UUID,
        at date: Date = Date()
    ) throws {
        guard let store else { return }
        let previousIndex = ids.compactMap { id in
            activeRegisterSummaries.firstIndex { $0.id == id }
        }.min()
        let selectionMoved = selectedRegisterID.map(ids.contains) ?? false
        _ = try store.moveRegisters(ids: ids, toPutboard: destinationID, at: date)
        storeDidMutate()
        if usesLazyLoading {
            scheduleLazyReload(
                completion: .restoreSelection(
                    previousIndex: previousIndex,
                    selectionRemoved: selectionMoved
                )
            )
            return
        }
        loadRegisters()
        restoreSelection(afterMutatingAt: previousIndex, selectionRemoved: selectionMoved)
    }

    func deleteRegister(id: UUID, at date: Date = Date()) throws {
        guard let store else { return }
        let previousIndex = activeRegisterSummaries.firstIndex { $0.id == id }
        let wasSelected = selectedRegisterID == id
        try store.deleteRegister(id: id)
        storeDidMutate()
        if usesLazyLoading {
            scheduleLazyReload(
                completion: .restoreSelection(
                    previousIndex: previousIndex,
                    selectionRemoved: wasSelected
                )
            )
            return
        }
        loadRegisters()
        restoreSelection(afterMutatingAt: previousIndex, selectionRemoved: wasSelected)
    }

    func deleteSelectedRegister() throws {
        guard let selectedRegisterID else { return }
        try deleteRegister(id: selectedRegisterID)
    }
}
