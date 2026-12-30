import Foundation

extension OverlayStore {
    func selectRegisterBin(id: UUID) {
        guard registerBins.contains(where: { $0.id == id }) else { return }
        if isRegisterBinAccessible(id) {
            guard activeRegisterBinID != id else { return }
            activateRegisterBin(id)
            return
        }
        beginUnlock(of: id)
    }

    func showNextRegisterBin() {
        if !isPresented {
            markPresented()
        }
        cycleRegisterBin(by: 1)
    }

    func showPreviousRegisterBin() {
        if !isPresented {
            markPresented()
        }
        cycleRegisterBin(by: -1)
    }

    func cycleRegisterBin(by offset: Int) {
        let accessible = accessibleRegisterBins
        guard !accessible.isEmpty else { return }
        let count = accessible.count
        let targetIndex: Int
        if let current = accessible.firstIndex(where: { $0.id == activeRegisterBinID }) {
            targetIndex = ((current + offset) % count + count) % count
        } else {
            targetIndex = offset >= 0 ? 0 : count - 1
        }
        activateRegisterBin(accessible[targetIndex].id)
    }

    @discardableResult
    func addRegisterBin(at date: Date = Date()) -> RegisterBinSnapshot? {
        guard let store else { return nil }
        guard
            let board = try? store.createRegisterBin(
                name: RegisterBinRules.defaultName,
                color: RegisterBinRules.defaultColor,
                at: date
            )
        else {
            return nil
        }
        loadRegisterBins()
        activateRegisterBin(board.id)
        setEditingRegisterBinID(board.id)
        storeDidMutate()
        return board
    }

    func beginRenamingRegisterBin(id: UUID) {
        guard registerBins.contains(where: { $0.id == id && $0.isCustom }),
            isRegisterBinAccessible(id)
        else { return }
        setEditingRegisterBinID(id)
    }

    func commitRename(of id: UUID, to name: String, at date: Date = Date()) {
        setEditingRegisterBinID(nil)
        do {
            try renameRegisterBin(id: id, to: name, at: date)
        } catch {
            // Inaccessible or missing RegisterBin: rejected without mutation.
        }
    }

    func cancelRename() {
        setEditingRegisterBinID(nil)
    }

    func renameRegisterBin(id: UUID, to name: String, at date: Date = Date()) throws {
        guard let store else { return }
        guard isRegisterBinAccessible(id) else {
            throw RegisterBinAccessError.inaccessibleRegisterBin(id)
        }
        _ = try store.renameRegisterBin(id: id, to: name, at: date)
        loadRegisterBins()
        storeDidMutate()
    }

    func recolorRegisterBin(id: UUID, color: RegisterBinPalette, at date: Date = Date()) throws {
        guard let store else { return }
        guard isRegisterBinAccessible(id) else {
            throw RegisterBinAccessError.inaccessibleRegisterBin(id)
        }
        _ = try store.recolorRegisterBin(id: id, color: color, at: date)
        loadRegisterBins()
        storeDidMutate()
    }

    func deleteRegisterBin(id: UUID, at date: Date = Date()) throws {
        guard let store else { return }
        guard isRegisterBinAccessible(id) else {
            throw RegisterBinAccessError.inaccessibleRegisterBin(id)
        }
        invalidatePendingUnlockAction()
        let wasActive = activeRegisterBinID == id
        try store.deleteCustomRegisterBin(id: id, at: date)
        removeSessionUnlockedRegisterBinID(id)
        if editingRegisterBinID == id {
            setEditingRegisterBinID(nil)
        }
        loadRegisterBins()
        if wasActive || !registerBins.contains(where: { $0.id == activeRegisterBinID }) {
            setActiveRegisterBinID(RegisterBinIdentifiers.clipboardHistory)
            persistLastViewedRegisterBin(activeRegisterBinID)
            resetBoardPresentationAndLoadRegisters()
        }
        storeDidMutate()
    }

    func reorderRegisterBins(_ orderedCustomIDs: [UUID], at date: Date = Date()) throws {
        guard let store else { return }
        try store.reorderRegisterBins(orderedCustomIDs, at: date)
        loadRegisterBins()
        storeDidMutate()
    }

    func moveRegisterBinTab(id: UUID, to targetID: UUID, at date: Date = Date()) {
        guard id != targetID else { return }
        var ids = registerBins.filter(\.isCustom).map(\.id)
        guard let sourceIndex = ids.firstIndex(of: id),
            let targetIndex = ids.firstIndex(of: targetID)
        else {
            return
        }
        let moved = ids.remove(at: sourceIndex)
        ids.insert(moved, at: min(targetIndex, ids.count))
        try? reorderRegisterBins(ids, at: date)
    }

    func otherRegisterBins(for register: RegisterSnapshot) -> [RegisterBinSnapshot] {
        registerBins.filter { $0.id != register.registerBinID && isRegisterBinAccessible($0.id) }
    }

    /// Move-to-RegisterBin destinations for the active context-menu target.
    /// Single selections omit their own RegisterBin; a mixed-RegisterBin bulk selection
    /// offers every accessible RegisterBin because already-resident members are ignored.
    func contextMenuMoveDestinations(
        for registerID: UUID,
        source: RegisterSnapshot
    ) -> [RegisterBinSnapshot] {
        let target = contextMenuTarget(for: registerID)
        guard target.isBulk else { return otherRegisterBins(for: source) }
        let selectedBoardIDs = Set(
            target.orderedRegisterIDs.compactMap { id -> UUID? in
                visibleRegisterSummaries.first(where: { $0.id == id })?.registerBinID
                    ?? loadedRegister(for: id)?.snapshot.registerBinID
            }
        )
        return registerBins.filter { board in
            guard isRegisterBinAccessible(board.id) else { return false }
            if selectedBoardIDs.count == 1, selectedBoardIDs.contains(board.id) {
                return false
            }
            return true
        }
    }

    func loadRegisterBins(enforceActiveAccessibility: Bool = true) {
        guard let store else {
            setRegisterBins([.clipboardHistory()])
            loadLockedRegisterBins(enforcingActiveAccessibility: enforceActiveAccessibility)
            return
        }
        var loaded = (try? store.registerBins()) ?? []
        if !loaded.contains(where: { $0.id == RegisterBinIdentifiers.clipboardHistory }) {
            loaded.insert(.clipboardHistory(), at: 0)
        }
        setRegisterBins(loaded)
        loadLockedRegisterBins(enforcingActiveAccessibility: enforceActiveAccessibility)
    }

    func activateRegisterBin(_ id: UUID) {
        invalidatePendingUnlockAction()
        performRegisterBinActivation(id)
    }

    func performRegisterBinActivation(_ id: UUID) {
        setActiveRegisterBinID(id)
        persistLastViewedRegisterBin(id)
        resetBoardPresentationAndLoadRegisters()
    }

    func restoreLastViewedRegisterBin() {
        var stored: UUID?
        if let store, let id = try? store.lastViewedRegisterBinID() {
            stored = id
        }
        if let stored,
            registerBins.contains(where: { $0.id == stored }),
            isRegisterBinAccessible(stored)
        {
            setActiveRegisterBinID(stored)
        } else {
            setActiveRegisterBinID(RegisterBinIdentifiers.clipboardHistory)
        }
    }

    func persistLastViewedRegisterBin(_ id: UUID) {
        try? store?.setLastViewedRegisterBinID(id)
    }
}
