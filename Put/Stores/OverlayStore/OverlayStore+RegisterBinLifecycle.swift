import Foundation

extension OverlayStore {
	func loadRegisterBins(enforceActiveAccessibility: Bool = true) {
		guard let store else {
			setRegisterBins([.clipboardHistory()])
			loadLockedRegisterBins(
				enforcingActiveAccessibility: enforceActiveAccessibility
			)
			return
		}
		var loaded = (try? store.registerBins()) ?? []
		if !loaded.contains(where: {
			$0.id == RegisterBinIdentifiers.clipboardHistory
		}) {
			loaded.insert(.clipboardHistory(), at: 0)
		}
		setRegisterBins(loaded)
		loadLockedRegisterBins(
			enforcingActiveAccessibility: enforceActiveAccessibility
		)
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
