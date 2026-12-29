import Foundation

extension OverlayStore {
    func moveRegister(
        id: UUID,
        to destinationID: UUID,
        at date: Date = Date()
    ) throws {
        guard let store else { return }
        let previousIndex = visibleRegisters.firstIndex { $0.id == id }
        let wasSelected = selectedRegisterID == id
        _ = try store.moveRegister(id: id, toPutboard: destinationID, at: date)
        loadRegisters()
        storeDidMutate()
        if wasSelected {
            selectNeighbor(around: previousIndex)
        } else if let selectedRegisterID,
            visibleRegisters.contains(where: { $0.id == selectedRegisterID })
        {
            return
        } else {
            setSelectedRegisterID(visibleRegisters.first?.id)
        }
    }

    func moveRegisters(
        ids: [UUID],
        to destinationID: UUID,
        at date: Date = Date()
    ) throws {
        guard let store else { return }
        let previousIndex = ids.compactMap { id in
            visibleRegisters.firstIndex { $0.id == id }
        }.min()
        let selectionMoved = selectedRegisterID.map(ids.contains) ?? false
        _ = try store.moveRegisters(ids: ids, toPutboard: destinationID, at: date)
        loadRegisters()
        storeDidMutate()
        if selectionMoved {
            selectNeighbor(around: previousIndex)
        } else if let selectedRegisterID,
            visibleRegisters.contains(where: { $0.id == selectedRegisterID })
        {
            return
        } else {
            setSelectedRegisterID(visibleRegisters.first?.id)
        }
    }

    func deleteRegister(id: UUID, at date: Date = Date()) throws {
        guard let store else { return }
        let previousIndex = visibleRegisters.firstIndex { $0.id == id }
        let wasSelected = selectedRegisterID == id
        try store.deleteRegister(id: id)
        loadRegisters()
        storeDidMutate()
        if wasSelected {
            selectNeighbor(around: previousIndex)
        } else if let selectedRegisterID,
            visibleRegisters.contains(where: { $0.id == selectedRegisterID })
        {
            return
        } else {
            setSelectedRegisterID(visibleRegisters.first?.id)
        }
    }

    func deleteSelectedRegister() throws {
        guard let selectedRegisterID else { return }
        try deleteRegister(id: selectedRegisterID)
    }
}
