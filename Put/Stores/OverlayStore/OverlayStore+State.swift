import Foundation

extension OverlayStore {
	// MARK: - Internal state updates for extensions

	func setLockedRegisterBinIDs(_ ids: Set<UUID>) {
		lockedRegisterBinIDs = ids
	}

	func insertLockedRegisterBinID(_ id: UUID) {
		lockedRegisterBinIDs.insert(id)
	}

	func setSessionUnlockedRegisterBinIDs(_ ids: Set<UUID>) {
		sessionUnlockedRegisterBinIDs = ids
	}

	func insertSessionUnlockedRegisterBinID(_ id: UUID) {
		sessionUnlockedRegisterBinIDs.insert(id)
	}

	func removeSessionUnlockedRegisterBinID(_ id: UUID) {
		sessionUnlockedRegisterBinIDs.remove(id)
	}

	func intersectSessionUnlockedRegisterBinIDs(with ids: Set<UUID>) {
		sessionUnlockedRegisterBinIDs.formIntersection(ids)
	}

	func setRegisterBins(_ boards: [RegisterBinSnapshot]) {
		let previous = sourceAppScopeRegisterBinIDs()
		registerBins = boards
		normalizeSearchFiltersAfterRegisterBinChange(
			reloadWhenScopeUnchanged: previous != sourceAppScopeRegisterBinIDs()
		)
	}

	func storeDidMutate() {
		search.invalidate()
		onStoreMutated?()
	}

	func showNotice(_ message: String) {
		onNotice?(.notice(message: message))
	}

	func setActiveRegisterBinID(_ id: UUID) {
		activeRegisterBinID = id
	}

	func setEditingRegisterBinID(_ id: UUID?) {
		editingRegisterBinID = id
	}

	func setSelectedRegisterID(_ id: UUID?) {
		selectOnly(id)
	}

	func selectOnly(_ id: UUID?) {
		if previewRegisterID != id {
			dismissPreview()
		}
		selection.selectOnly(id)
	}

	func resetBoardPresentationAndLoadRegisters() {
		resetBoardPresentation()
		scheduleLazySummaryLoad(completion: .selectFirstVisibleAndScrollToStart)
	}

	func resetBoardPresentation() {
		dismissPreview()
		filterPopoverWindowNumber = nil
		isFilterPopoverPresented = false
		isSuggestionListPresented = false
		search.reset(in: searchScope)
		searchSelectionBeforeSearch = nil
		searchSessionDidMutate = false
		searchResetToken += 1
		scrollToStartToken += 1
		clearLazyRegisterData()
		selectOnly(nil)
		if isSearchExpanded {
			scheduleSearchSourceAppsLoad()
		}
	}
}
