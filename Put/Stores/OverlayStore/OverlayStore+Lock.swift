import Foundation

extension OverlayStore {
    // MARK: - Shared accessible-RegisterBin query

    /// RegisterBins whose Registers may be loaded and displayed in this presentation.
    /// Other surfaces without an overlay session should use `isRegisterBinLocked` or
    /// pass an empty session set to the same accessibility rule.
    var accessibleRegisterBins: [RegisterBinSnapshot] {
        registerBins.filter { isRegisterBinAccessible($0.id) }
    }

    var accessibleRegisterBinIDs: Set<UUID> {
        Set(accessibleRegisterBins.map(\.id))
    }

    func isRegisterBinLocked(_ id: UUID) -> Bool {
        lockedRegisterBinIDs.contains(id)
    }

    func isRegisterBinSessionUnlocked(_ id: UUID) -> Bool {
        sessionUnlockedRegisterBinIDs.contains(id)
    }

    /// The single RegisterBin access rule: Clipboard History is always accessible;
    /// a custom RegisterBin is accessible only when unlocked or session-unlocked,
    /// and only when the injected shared access seam allows it.
    func isRegisterBinAccessible(_ id: UUID) -> Bool {
        let lockAccessible: Bool
        if id == RegisterBinIdentifiers.clipboardHistory {
            lockAccessible = true
        } else if let board = registerBins.first(where: { $0.id == id }), board.isClipboardHistory {
            lockAccessible = true
        } else {
            lockAccessible =
                !lockedRegisterBinIDs.contains(id) || sessionUnlockedRegisterBinIDs.contains(id)
        }
        guard lockAccessible else { return false }
        if let store {
            if let allowed = try? registerBinAccess.isRegisterBinAccessible(id, in: store),
                !allowed
            {
                return false
            }
        }
        return true
    }

    // MARK: - Availability and lock actions

    var registerBinUnlockAvailability: RegisterBinUnlockAvailability {
        unlockProvider.availability()
    }

    var isRegisterBinAuthenticationAvailable: Bool {
        registerBinUnlockAvailability.isAvailable
    }

    var registerBinUnlockUnavailableReason: String? {
        registerBinUnlockAvailability.unavailableReason
    }

    func canLockRegisterBin(id: UUID) -> Bool {
        guard let board = registerBins.first(where: { $0.id == id }), board.isCustom else {
            return false
        }
        guard isRegisterBinAccessible(id) else { return false }
        return isRegisterBinAuthenticationAvailable
    }

    /// Locks a custom RegisterBin device-locally. Locking the active RegisterBin
    /// immediately returns the overlay to Clipboard History with reset presentation.
    @discardableResult
    func lockRegisterBin(id: UUID) -> Bool {
        guard let board = registerBins.first(where: { $0.id == id }), board.isCustom else {
            return false
        }
        guard isRegisterBinAccessible(id) else { return false }
        let availability = unlockProvider.availability()
        guard availability.isAvailable else {
            showNotice(
                availability.unavailableReason
                    ?? "Device-owner authentication is unavailable on this Mac."
            )
            return false
        }
        invalidatePendingUnlockAction()
        insertLockedRegisterBinID(id)
        removeSessionUnlockedRegisterBinID(id)
        persistLockedRegisterBins()
        if editingRegisterBinID == id {
            setEditingRegisterBinID(nil)
        }
        if activeRegisterBinID == id {
            setActiveRegisterBinID(RegisterBinIdentifiers.clipboardHistory)
            persistLastViewedRegisterBin(RegisterBinIdentifiers.clipboardHistory)
            resetBoardPresentationAndLoadRegisters()
        }
        normalizeSearchFiltersAfterRegisterBinChange()
        return true
    }

    /// Authenticates and unlocks a locked custom RegisterBin for this overlay session.
    func unlockRegisterBin(id: UUID) {
        guard let board = registerBins.first(where: { $0.id == id }), board.isCustom else { return }
        guard !isRegisterBinAccessible(id) else { return }
        beginUnlock(of: id)
    }

    func unlockReason(forRegisterBinWithID id: UUID) -> String {
        let name = registerBins.first { $0.id == id }?.name ?? "Bin"
        return "Unlock “\(name)” to view its Registers."
    }

    // The system prompt can activate another process and receive global mouse clicks.
    var isAuthenticatingRegisterBin: Bool {
        pendingUnlockTask?.isCancelled == false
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
        let reason = unlockReason(forRegisterBinWithID: id)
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
            self.pendingUnlockTask = nil
            self.onAuthenticationChange?()
            self.completeUnlock(of: id, outcome: outcome, generation: generation)
        }
        pendingUnlockTask = task
        onAuthenticationChange?()
    }

    private func completeUnlock(
        of id: UUID,
        outcome: RegisterBinUnlockOutcome,
        generation: Int
    ) {
        guard generation == unlockActionGeneration, isPresented else { return }
        switch outcome {
        case .unlocked:
            guard registerBins.contains(where: { $0.id == id && $0.isCustom }) else { return }
            if lockedRegisterBinIDs.contains(id) {
                insertSessionUnlockedRegisterBinID(id)
            }
            guard isRegisterBinAccessible(id) else { return }
            performRegisterBinActivation(id)
        case .cancelled:
            break
        case .failed(let message):
            showNotice(message.isEmpty ? "Could not unlock Bin." : message)
        case .unavailable(let reason):
            showNotice(reason)
        }
    }

    // MARK: - Device-local lock state

    /// Loads locked UUIDs from device-local settings, ignoring/pruning stale IDs,
    /// Clipboard History, and malformed values.
    func loadLockedRegisterBins(enforcingActiveAccessibility: Bool) {
        guard let store else {
            setLockedRegisterBinIDs([])
            setSessionUnlockedRegisterBinIDs([])
            return
        }
        let stored = (try? store.lockedRegisterBinIDs()) ?? []
        let validCustomIDs = Set(registerBins.filter(\.isCustom).map(\.id))
        let pruned = stored.intersection(validCustomIDs)
        if pruned != stored {
            try? store.setLockedRegisterBinIDs(pruned)
        }
        setLockedRegisterBinIDs(pruned)
        intersectSessionUnlockedRegisterBinIDs(with: pruned)
        if let editingID = editingRegisterBinID, !isRegisterBinAccessible(editingID) {
            setEditingRegisterBinID(nil)
        }
        if enforcingActiveAccessibility, isPresented, !isRegisterBinAccessible(activeRegisterBinID) {
            setActiveRegisterBinID(RegisterBinIdentifiers.clipboardHistory)
            persistLastViewedRegisterBin(RegisterBinIdentifiers.clipboardHistory)
            resetBoardPresentationAndLoadRegisters()
        }
        normalizeSearchFiltersAfterRegisterBinChange()
    }

    func persistLockedRegisterBins() {
        try? store?.setLockedRegisterBinIDs(lockedRegisterBinIDs)
    }

    func invalidatePendingUnlockAction() {
        unlockActionGeneration += 1
        guard isAuthenticatingRegisterBin else { return }
        pendingUnlockTask?.cancel()
        onAuthenticationChange?()
    }

    /// Test seam: waits for the most recently started unlock action.
    func waitForPendingUnlock() async {
        await pendingUnlockTask?.value
    }
}
