import Foundation

extension OverlayStore {
	var activeRegisterBin: RegisterBinSnapshot {
		registerBins.first { $0.id == activeRegisterBinID }
			?? .clipboardHistory()
	}

	/// Registers in the active RegisterBin currently loaded for the visible viewport.
	var registers: [RegisterSnapshot] {
		activeRegisterSummaries.compactMap { loadedRegisters[$0.id]?.snapshot }
	}

	/// Registers in the active RegisterBin matching the current query, in order.
	var visibleRegisters: [RegisterSnapshot] {
		visibleRegisterSummaries.compactMap { loadedRegisters[$0.id]?.snapshot }
	}

	var filteredRegisters: [RegisterSnapshot] {
		visibleRegisters
	}

	var isEditingRegisterBinName: Bool {
		editingRegisterBinID != nil
	}

	var isPreviewPresented: Bool {
		previewRegisterID != nil
	}

	func isPreviewPresented(for registerID: UUID) -> Bool {
		previewRegisterID == registerID && selectedRegisterID == registerID
	}

	/// Card drag payload carrying the internal Put payload and lazy image-file export.
	/// Selected cards drag the whole visible selection; unselected cards drag only themselves.
	func dragPayload(for register: RegisterSnapshot) -> RegisterDragPayload {
		let isSelectedVisible =
			selection.selectedIDs.contains(register.id)
			&& visibleRegisterIndices[register.id] != nil
		let internalPayload: PutDragPayload =
			isSelectedVisible
			? .registers(selectedRegisterIDsInVisibleOrder)
			: .register(register.id)
		return RegisterDragPayload(
			register: register,
			internalPayload: internalPayload,
			provider: dragProvider
		)
	}

	func togglePreview() {
		guard let selectedRegisterID, loadedRegisters[selectedRegisterID] != nil
		else {
			dismissPreview()
			return
		}
		if previewRegisterID == selectedRegisterID {
			dismissPreview()
		} else {
			previewRegisterID = selectedRegisterID
		}
	}

	func dismissPreview() {
		previewRegisterID = nil
		previewPopoverWindowNumber = nil
	}

	func setPreviewPopoverWindowNumber(_ windowNumber: Int?) {
		guard let windowNumber else { return }
		previewPopoverWindowNumber = windowNumber
	}

	func isPreviewPopoverWindowNumber(_ windowNumber: Int) -> Bool {
		previewPopoverWindowNumber == windowNumber
	}

	func setFilterPopoverWindowNumber(_ windowNumber: Int?) {
		filterPopoverWindowNumber = windowNumber
	}

	func isFilterPopoverWindowNumber(_ windowNumber: Int) -> Bool {
		filterPopoverWindowNumber == windowNumber
	}

	func setFilterPopoverPresented(_ presented: Bool) {
		isFilterPopoverPresented = presented
	}

	func dismissFilterPopover() {
		isFilterPopoverPresented = false
		filterPopoverDismissToken += 1
	}

	func setSuggestionListPresented(_ presented: Bool) {
		isSuggestionListPresented = presented
	}

	func dismissSuggestionList() {
		isSuggestionListPresented = false
		suggestionListDismissToken += 1
	}

	func displayedRegister(for id: UUID) -> LoadedRegister? {
		guard isPresented, let index = visibleRegisterIndices[id],
			let loaded = loadedRegisters[id]
		else { return nil }
		let snapshotOwner =
			loaded.snapshot.registerBinID
			?? RegisterBinIdentifiers.clipboardHistory
		if let summaryOwner = visibleRegisterOwner(at: index),
			summaryOwner != snapshotOwner,
			!isRegisterBinAccessible(summaryOwner)
		{
			return nil
		}
		return isRegisterBinAccessible(snapshotOwner) ? loaded : nil
	}

	func dragPayload(forRegisterID id: UUID) -> RegisterDragPayload? {
		displayedRegister(for: id).map { dragPayload(for: $0.snapshot) }
	}

	var activePlainTextGlyph: String? {
		guard !alwaysPastePlainText, isPlainTextModifierHeld else { return nil }
		return "character.text.justify"
	}

	var emptyState: RegisterBinEmptyState? {
		if (isLoadingSummaries || isPreparingVisibleRegisters)
			&& activeRegisterSummaries.isEmpty
		{
			return nil
		}
		if displayedHasSearchCriteria && visibleRegisterSummaries.isEmpty {
			return .noSearchResults
		}
		guard
			(dismissedRegisterCounts?.active ?? activeRegisterSummaries.count)
				== 0
		else {
			return nil
		}
		return activeRegisterBin.isClipboardHistory
			? .clipboardHistory : .customRegisterBin
	}
}
