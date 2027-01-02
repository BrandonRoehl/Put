import Foundation

extension OverlayStore {
	// MARK: - Lazy summary loading

	enum SelectionAfterSummaryLoad {
		case selectFirstVisibleAndScrollToStart
		case keepSelection
		case keepSelectionAndRevealSelection
		case restoreSearchSelection(previous: UUID?)
		case reload(hadSearchCriteria: Bool, preservingPreview: Bool)
		case restoreSelection(previousIndex: Int?, selectionRemoved: Bool)
	}

	func scheduleLazySummaryLoad(completion: SelectionAfterSummaryLoad) {
		if isPreparingVisibleRegisters {
			// The previous query's visible batch can still complete after cancellation.
			registerDataGeneration += 1
			cancelAllViewportRequests()
			isPreparingVisibleRegisters = false
		}
		let query = search.query
		let scope = summaryRegisterBinIDs(for: query)
		guard !scope.isEmpty else {
			clearLazyRegisterData()
			setSelectedRegisterID(nil)
			return
		}
		isLoadingSummaries = true
		search.load(scope: scope) { [weak self] in
			self?.summaryRegisterBinIDs(for: query) ?? []
		} deliver: { [weak self] result in
			await self?.applyLazySummaryLoad(
				result,
				scope: scope,
				completion: completion
			)
		}
	}

	private func applyLazySummaryLoad(
		_ result: RegisterSummaryList?,
		scope: [UUID],
		completion: SelectionAfterSummaryLoad
	) async {
		isLoadingSummaries = false
		let list = result ?? RegisterSummaryList(active: [], visible: [])
		let previousPreviewSummary: RegisterSummary?
		if case .reload(_, true) = completion, let previewRegisterID {
			previousPreviewSummary = visibleRegisterSummaries.first {
				$0.id == previewRegisterID
			}
		} else {
			previousPreviewSummary = nil
		}
		registerDataGeneration += 1
		viewportLoadGeneration += 1
		let generation = registerDataGeneration
		cancelAllViewportRequests()

		var range = replacementVisibleRange(
			in: list.visible,
			completion: completion
		)
		var prepared: [UUID: LoadedRegister] = [:]
		var attemptedIDs: Set<UUID> = []

		while true {
			let preparedRange = RegisterStripViewport.preparedRange(
				for: range,
				registerCount: list.visible.count
			)
			let preparedIDs = Set(list.visible[preparedRange].map(\.id))
			prepared = prepared.filter { preparedIDs.contains($0.key) }
			attemptedIDs.formIntersection(preparedIDs)
			// A clipboard capture can refresh the list while a popover stays open.
			if let summary = previousPreviewSummary,
				list.visible[preparedRange].contains(summary),
				let loaded = loadedRegister(for: summary.id)
			{
				prepared[summary.id] = loaded
			}
			let missingIDs = list.visible[range].map(\.id).filter {
				prepared[$0] == nil && !attemptedIDs.contains($0)
			}
			guard !missingIDs.isEmpty else { break }
			attemptedIDs.formUnion(missingIDs)

			if !isPreparingVisibleRegisters {
				isPreparingVisibleRegisters = true
				retainDisplayedViewport()
			}
			let request = startViewportRequest(
				ids: missingIDs,
				dataGeneration: generation,
				loader: loader
			)
			let outcome = await request.task.value
			guard !Task.isCancelled, isPresented,
				generation == registerDataGeneration,
				summaryRegisterBinIDs(for: search.query) == scope
			else { return }
			if case .loaded(let loaded) = outcome {
				let requestedIDs = Set(missingIDs)
				for item in loaded
				where requestedIDs.contains(item.snapshot.id)
					&& isRegisterAccessible(item.snapshot)
				{
					prepared[item.snapshot.id] = item
				}
			}
			range = replacementVisibleRange(
				in: list.visible,
				completion: completion
			)
		}
		let previousSelection = selectedRegisterID
		let previousSelectedIDs = selectedRegisterIDs
		let previousActiveIndex: Int?
		if case .reload(let hadSearchCriteria, _) = completion,
			hadSearchCriteria,
			let previousSelection
		{
			previousActiveIndex = activeRegisterSummaries.firstIndex {
				$0.id == previousSelection
			}
		} else {
			previousActiveIndex = nil
		}
		// One synchronous adoption keeps selection, drag, Quick Paste, and rendering on the
		// same revision. Failed or absent visible payloads use the existing placeholders.
		isPreparingVisibleRegisters = false
		visibleIndexRange = range
		activeRegisterSummaries = list.active
		visibleRegisterSummaries = list.visible
		displayedScope = scope
		displayedHasSearchCriteria = hasSearchCriteria
		displayedSearchQuery = search.query
		displayedRevision += 1
		invalidateRegisterAction()
		if previousPreviewSummary == nil { dismissPreview() }
		loadedRegisters = prepared

		switch completion {
		case .selectFirstVisibleAndScrollToStart:
			selectOnly(visibleRegisterSummaries.first?.id)
			scrollToStartToken += 1
		case .keepSelection:
			break
		case .keepSelectionAndRevealSelection:
			scrollToSelectionToken += 1
		case .restoreSearchSelection(let previous):
			if let previous,
				activeRegisterSummaries.contains(where: { $0.id == previous })
			{
				selectOnly(previous)
			} else if let selectedRegisterID,
				activeRegisterSummaries.contains(where: {
					$0.id == selectedRegisterID
				})
			{
				selectOnly(selectedRegisterID)
			} else {
				selectOnly(visibleRegisterSummaries.first?.id)
			}
			scrollToSelectionToken += 1
		case .reload(let hadSearchCriteria, _):
			reconcileSelectionAfterReload(
				previousSelection: previousSelection,
				previousSelectedIDs: previousSelectedIDs,
				previousActiveIndex: previousActiveIndex,
				hadSearchCriteria: hadSearchCriteria
			)
		case .restoreSelection(let previousIndex, let selectionRemoved):
			restoreSelection(
				afterMutatingAt: previousIndex,
				selectionRemoved: selectionRemoved
			)
		}

		await loadSnapshotsForVisibleRangeIfNeeded(skipping: attemptedIDs)
	}
}
