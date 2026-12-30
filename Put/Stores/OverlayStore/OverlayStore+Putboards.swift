import Foundation

extension OverlayStore {
    func selectPutboard(id: UUID) {
        guard putboards.contains(where: { $0.id == id }) else { return }
        if isPutboardAccessible(id) {
            guard activePutboardID != id else { return }
            activatePutboard(id)
            return
        }
        beginUnlock(of: id)
    }

    func showNextPutboard() {
        if !isPresented {
            markPresented()
        }
        cyclePutboard(by: 1)
    }

    func showPreviousPutboard() {
        if !isPresented {
            markPresented()
        }
        cyclePutboard(by: -1)
    }

    func cyclePutboard(by offset: Int) {
        let accessible = accessiblePutboards
        guard !accessible.isEmpty else { return }
        let count = accessible.count
        let targetIndex: Int
        if let current = accessible.firstIndex(where: { $0.id == activePutboardID }) {
            targetIndex = ((current + offset) % count + count) % count
        } else {
            targetIndex = offset >= 0 ? 0 : count - 1
        }
        activatePutboard(accessible[targetIndex].id)
    }

    @discardableResult
    func addPutboard(at date: Date = Date()) -> PutboardSnapshot? {
        guard let store else { return nil }
        guard
            let board = try? store.createPutboard(
                name: PutboardRules.defaultName,
                color: PutboardRules.defaultColor,
                at: date
            )
        else {
            return nil
        }
        loadPutboards()
        activatePutboard(board.id)
        setEditingPutboardID(board.id)
        storeDidMutate()
        return board
    }

    func beginRenamingPutboard(id: UUID) {
        guard putboards.contains(where: { $0.id == id && $0.isCustom }),
            isPutboardAccessible(id)
        else { return }
        setEditingPutboardID(id)
    }

    func commitRename(of id: UUID, to name: String, at date: Date = Date()) {
        setEditingPutboardID(nil)
        do {
            try renamePutboard(id: id, to: name, at: date)
        } catch {
            // Inaccessible or missing Putboard: rejected without mutation.
        }
    }

    func cancelRename() {
        setEditingPutboardID(nil)
    }

    func renamePutboard(id: UUID, to name: String, at date: Date = Date()) throws {
        guard let store else { return }
        guard isPutboardAccessible(id) else {
            throw PutboardAccessError.inaccessiblePutboard(id)
        }
        _ = try store.renamePutboard(id: id, to: name, at: date)
        loadPutboards()
        storeDidMutate()
    }

    func recolorPutboard(id: UUID, color: PutboardPalette, at date: Date = Date()) throws {
        guard let store else { return }
        guard isPutboardAccessible(id) else {
            throw PutboardAccessError.inaccessiblePutboard(id)
        }
        _ = try store.recolorPutboard(id: id, color: color, at: date)
        loadPutboards()
        storeDidMutate()
    }

    func deletePutboard(id: UUID, at date: Date = Date()) throws {
        guard let store else { return }
        guard isPutboardAccessible(id) else {
            throw PutboardAccessError.inaccessiblePutboard(id)
        }
        invalidatePendingUnlockAction()
        let wasActive = activePutboardID == id
        try store.deleteCustomPutboard(id: id, at: date)
        removeSessionUnlockedPutboardID(id)
        if editingPutboardID == id {
            setEditingPutboardID(nil)
        }
        loadPutboards()
        if wasActive || !putboards.contains(where: { $0.id == activePutboardID }) {
            setActivePutboardID(PutboardIdentifiers.clipboardHistory)
            persistLastViewedPutboard(activePutboardID)
            resetBoardPresentationAndLoadRegisters()
        }
        storeDidMutate()
    }

    func reorderPutboards(_ orderedCustomIDs: [UUID], at date: Date = Date()) throws {
        guard let store else { return }
        try store.reorderPutboards(orderedCustomIDs, at: date)
        loadPutboards()
        storeDidMutate()
    }

    func movePutboardTab(id: UUID, to targetID: UUID, at date: Date = Date()) {
        guard id != targetID else { return }
        var ids = putboards.filter(\.isCustom).map(\.id)
        guard let sourceIndex = ids.firstIndex(of: id),
            let targetIndex = ids.firstIndex(of: targetID)
        else {
            return
        }
        let moved = ids.remove(at: sourceIndex)
        ids.insert(moved, at: min(targetIndex, ids.count))
        try? reorderPutboards(ids, at: date)
    }

    func otherPutboards(for register: RegisterSnapshot) -> [PutboardSnapshot] {
        putboards.filter { $0.id != register.putboardID && isPutboardAccessible($0.id) }
    }

    /// Move-to-Putboard destinations for the active context-menu target.
    /// Single selections omit their own Putboard; a mixed-Putboard bulk selection
    /// offers every accessible Putboard because already-resident members are ignored.
    func contextMenuMoveDestinations(
        for registerID: UUID,
        source: RegisterSnapshot
    ) -> [PutboardSnapshot] {
        let target = contextMenuTarget(for: registerID)
        guard target.isBulk else { return otherPutboards(for: source) }
        let selectedBoardIDs = Set(
            target.orderedRegisterIDs.compactMap { id -> UUID? in
                visibleRegisterSummaries.first(where: { $0.id == id })?.putboardID
                    ?? loadedRegister(for: id)?.snapshot.putboardID
            }
        )
        return putboards.filter { board in
            guard isPutboardAccessible(board.id) else { return false }
            if selectedBoardIDs.count == 1, selectedBoardIDs.contains(board.id) {
                return false
            }
            return true
        }
    }

    func loadPutboards(enforceActiveAccessibility: Bool = true) {
        guard let store else {
            setPutboards([.clipboardHistory()])
            loadLockedPutboards(enforcingActiveAccessibility: enforceActiveAccessibility)
            return
        }
        var loaded = (try? store.putboards()) ?? []
        if !loaded.contains(where: { $0.id == PutboardIdentifiers.clipboardHistory }) {
            loaded.insert(.clipboardHistory(), at: 0)
        }
        setPutboards(loaded)
        loadLockedPutboards(enforcingActiveAccessibility: enforceActiveAccessibility)
    }

    func activatePutboard(_ id: UUID) {
        invalidatePendingUnlockAction()
        performPutboardActivation(id)
    }

    func performPutboardActivation(_ id: UUID) {
        setActivePutboardID(id)
        persistLastViewedPutboard(id)
        resetBoardPresentationAndLoadRegisters()
    }

    func restoreLastViewedPutboard() {
        var stored: UUID?
        if let store, let id = try? store.lastViewedPutboardID() {
            stored = id
        }
        if let stored,
            putboards.contains(where: { $0.id == stored }),
            isPutboardAccessible(stored)
        {
            setActivePutboardID(stored)
        } else {
            setActivePutboardID(PutboardIdentifiers.clipboardHistory)
        }
    }

    func persistLastViewedPutboard(_ id: UUID) {
        try? store?.setLastViewedPutboardID(id)
    }
}
