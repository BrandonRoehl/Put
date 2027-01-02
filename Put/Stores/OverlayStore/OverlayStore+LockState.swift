import Foundation

extension OverlayStore {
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
		if let editingID = editingRegisterBinID,
			!isRegisterBinAccessible(editingID)
		{
			setEditingRegisterBinID(nil)
		}
		if enforcingActiveAccessibility, isPresented,
			!isRegisterBinAccessible(activeRegisterBinID)
		{
			setActiveRegisterBinID(RegisterBinIdentifiers.clipboardHistory)
			persistLastViewedRegisterBin(
				RegisterBinIdentifiers.clipboardHistory
			)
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
