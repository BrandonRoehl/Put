import Foundation

extension OverlayStore {
    // MARK: - Shared accessible-Putboard query

    /// Putboards whose Registers may be loaded and displayed in this presentation.
    /// Other surfaces without an overlay session should use `isPutboardLocked` or
    /// pass an empty session set to the same accessibility rule.
    var accessiblePutboards: [PutboardSnapshot] {
        putboards.filter { isPutboardAccessible($0.id) }
    }

    var accessiblePutboardIDs: Set<UUID> {
        Set(accessiblePutboards.map(\.id))
    }

    func isPutboardLocked(_ id: UUID) -> Bool {
        lockedPutboardIDs.contains(id)
    }

    func isPutboardSessionUnlocked(_ id: UUID) -> Bool {
        sessionUnlockedPutboardIDs.contains(id)
    }

    /// The single Putboard access rule: Clipboard History is always accessible;
    /// a custom Putboard is accessible only when unlocked or session-unlocked,
    /// and only when the injected shared access seam allows it.
    func isPutboardAccessible(_ id: UUID) -> Bool {
        let lockAccessible: Bool
        if id == PutboardIdentifiers.clipboardHistory {
            lockAccessible = true
        } else if let board = putboards.first(where: { $0.id == id }), board.isClipboardHistory {
            lockAccessible = true
        } else {
            lockAccessible =
                !lockedPutboardIDs.contains(id) || sessionUnlockedPutboardIDs.contains(id)
        }
        guard lockAccessible else { return false }
        if let store {
            if let allowed = try? putboardAccess.isPutboardAccessible(id, in: store),
                !allowed
            {
                return false
            }
        }
        return true
    }

    // MARK: - Availability and lock actions

    var putboardUnlockAvailability: PutboardUnlockAvailability {
        unlockProvider.availability()
    }

    var isPutboardAuthenticationAvailable: Bool {
        putboardUnlockAvailability.isAvailable
    }

    var putboardUnlockUnavailableReason: String? {
        putboardUnlockAvailability.unavailableReason
    }

    func canLockPutboard(id: UUID) -> Bool {
        guard let board = putboards.first(where: { $0.id == id }), board.isCustom else {
            return false
        }
        guard isPutboardAccessible(id) else { return false }
        return isPutboardAuthenticationAvailable
    }

    /// Locks a custom Putboard device-locally. Locking the active Putboard
    /// immediately returns the overlay to Clipboard History with reset presentation.
    @discardableResult
    func lockPutboard(id: UUID) -> Bool {
        guard let board = putboards.first(where: { $0.id == id }), board.isCustom else {
            return false
        }
        guard isPutboardAccessible(id) else { return false }
        let availability = unlockProvider.availability()
        guard availability.isAvailable else {
            showNotice(
                availability.unavailableReason
                    ?? "Device-owner authentication is unavailable on this Mac."
            )
            return false
        }
        invalidatePendingUnlockAction()
        insertLockedPutboardID(id)
        removeSessionUnlockedPutboardID(id)
        persistLockedPutboards()
        if editingPutboardID == id {
            setEditingPutboardID(nil)
        }
        if activePutboardID == id {
            setActivePutboardID(PutboardIdentifiers.clipboardHistory)
            persistLastViewedPutboard(PutboardIdentifiers.clipboardHistory)
            resetBoardPresentationAndLoadRegisters()
        }
        normalizeSearchFiltersAfterPutboardChange()
        return true
    }

    /// Authenticates and unlocks a locked custom Putboard for this overlay session.
    func unlockPutboard(id: UUID) {
        guard let board = putboards.first(where: { $0.id == id }), board.isCustom else { return }
        guard !isPutboardAccessible(id) else { return }
        beginUnlock(of: id)
    }

    func unlockReason(forPutboardWithID id: UUID) -> String {
        let name = putboards.first { $0.id == id }?.name ?? "Putboard"
        return "Unlock “\(name)” to view its Registers."
    }

    func beginUnlock(of id: UUID) {
        let availability = unlockProvider.availability()
        guard availability.isAvailable else {
            showNotice(
                availability.unavailableReason
                    ?? "Device-owner authentication is unavailable on this Mac."
            )
            return
        }
        invalidatePendingUnlockAction()
        let generation = unlockActionGeneration
        let reason = unlockReason(forPutboardWithID: id)
        let provider = unlockProvider
        let task = Task { @MainActor [weak self] in
            let outcome = await provider.authenticate(reason: reason)
            guard let self,
                !Task.isCancelled,
                generation == self.unlockActionGeneration,
                self.isPresented
            else {
                return
            }
            self.completeUnlock(of: id, outcome: outcome, generation: generation)
        }
        pendingUnlockTask = task
    }

    private func completeUnlock(
        of id: UUID,
        outcome: PutboardUnlockOutcome,
        generation: Int
    ) {
        guard generation == unlockActionGeneration, isPresented else { return }
        switch outcome {
        case .unlocked:
            guard putboards.contains(where: { $0.id == id && $0.isCustom }) else { return }
            if lockedPutboardIDs.contains(id) {
                insertSessionUnlockedPutboardID(id)
            }
            guard isPutboardAccessible(id) else { return }
            performPutboardActivation(id)
        case .cancelled:
            break
        case .failed(let message):
            showNotice(message.isEmpty ? "Could not unlock Putboard." : message)
        case .unavailable(let reason):
            showNotice(reason)
        }
    }

    // MARK: - Device-local lock state

    /// Loads locked UUIDs from device-local settings, ignoring/pruning stale IDs,
    /// Clipboard History, and malformed values.
    func loadLockedPutboards(enforcingActiveAccessibility: Bool) {
        guard let store else {
            setLockedPutboardIDs([])
            setSessionUnlockedPutboardIDs([])
            return
        }
        let stored = (try? store.lockedPutboardIDs()) ?? []
        let validCustomIDs = Set(putboards.filter(\.isCustom).map(\.id))
        let pruned = stored.intersection(validCustomIDs)
        if pruned != stored {
            try? store.setLockedPutboardIDs(pruned)
        }
        setLockedPutboardIDs(pruned)
        intersectSessionUnlockedPutboardIDs(with: pruned)
        if let editingID = editingPutboardID, !isPutboardAccessible(editingID) {
            setEditingPutboardID(nil)
        }
        if enforcingActiveAccessibility, isPresented, !isPutboardAccessible(activePutboardID) {
            setActivePutboardID(PutboardIdentifiers.clipboardHistory)
            persistLastViewedPutboard(PutboardIdentifiers.clipboardHistory)
            resetBoardPresentationAndLoadRegisters()
        }
        normalizeSearchFiltersAfterPutboardChange()
    }

    func persistLockedPutboards() {
        try? store?.setLockedPutboardIDs(lockedPutboardIDs)
    }

    func invalidatePendingUnlockAction() {
        unlockActionGeneration += 1
        pendingUnlockTask?.cancel()
    }

    /// Test seam: waits for the most recently started unlock action.
    func waitForPendingUnlock() async {
        await pendingUnlockTask?.value
    }
}
