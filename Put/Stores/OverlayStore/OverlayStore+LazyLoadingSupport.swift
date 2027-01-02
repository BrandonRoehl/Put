import Foundation

extension OverlayStore {
	func replacementVisibleRange(
		in summaries: [RegisterSummary],
		completion: SelectionAfterSummaryLoad
	) -> Range<Int> {
		guard !summaries.isEmpty else { return 0..<0 }
		let startsAtBeginning: Bool
		switch completion {
		case .selectFirstVisibleAndScrollToStart:
			startsAtBeginning = true
		default:
			startsAtBeginning = false
		}
		if let geometry = viewportGeometry, geometry.width > 0 {
			var offset =
				startsAtBeginning
				? 0
				: RegisterStripViewport.clampedContentOffset(
					geometry.offset,
					viewportWidth: geometry.width,
					registerCount: summaries.count
				)
			if let index = replacementFocusRevealIndex(
				in: summaries,
				completion: completion
			) {
				offset = RegisterStripViewport.offsetRevealingCard(
					at: index,
					contentOffsetX: offset,
					viewportWidth: geometry.width
				)
			}
			let range = RegisterStripViewport.visibleRange(
				contentOffsetX: offset,
				viewportWidth: geometry.width,
				registerCount: summaries.count
			)
			if !range.isEmpty { return range }
			return 0..<1
		}
		if startsAtBeginning {
			return 0..<min(visibleIndexRange.count, summaries.count)
		}
		return clampedRange(for: visibleIndexRange, count: summaries.count)
	}

	private func replacementFocusRevealIndex(
		in summaries: [RegisterSummary],
		completion: SelectionAfterSummaryLoad
	) -> Int? {
		let focus = selectedRegisterID
		switch completion {
		case .restoreSearchSelection(let previous):
			return previous.flatMap { id in summaries.firstIndex { $0.id == id }
			}
				?? focus.flatMap { id in summaries.firstIndex { $0.id == id } }
				?? summaries.startIndex
		case .reload(let hadSearchCriteria, _):
			let currentIndex = focusedRegisterIndex
			if let currentIndex, summaries.indices.contains(currentIndex),
				summaries[currentIndex].id == focus
			{
				return nil
			}
			let nextIndex =
				focus.flatMap { id in summaries.firstIndex { $0.id == id } }
				?? (hadSearchCriteria ? nil : summaries.startIndex)
			return nextIndex == currentIndex ? nil : nextIndex
		default:
			return nil
		}
	}

	func clearLazyRegisterData() {
		search.cancelSummaries()
		registerDataGeneration += 1
		viewportLoadGeneration += 1
		cancelAllViewportRequests()
		isLoadingSummaries = false
		isPreparingVisibleRegisters = false
		displayedScope = []
		displayedHasSearchCriteria = false
		displayedSearchQuery = ""
		displayedRevision += 1
		invalidateRegisterAction()
		activeRegisterSummaries = []
		visibleRegisterSummaries = []
		loadedRegisters = [:]
		visibleIndexRange = 0..<0
	}

	func invalidateRegisterAction() {
		pendingRegisterActionTask?.cancel()
		pendingRegisterActionTask = nil
		registerActionGeneration += 1
	}

	func scheduleLazyReload(completion: SelectionAfterSummaryLoad) {
		search.invalidate()
		if isSearchExpanded {
			scheduleSearchSourceAppsLoad()
		}
		scheduleLazySummaryLoad(completion: completion)
	}

	/// Test seam: waits for the most recently scheduled Source app options load.
	func waitForPendingSourceAppsLoad() async {
		await search.choicesTask?.value
	}

	/// Test seam: the currently scheduled summary load, retained so replacement
	/// tests can await a displaced request after its replacement starts.
	func currentSummaryLoadTask() -> Task<Void, Never>? {
		search.summariesTask
	}

	/// Test seam: waits for the most recently scheduled summary load (and its viewport load).
	func waitForPendingSummaryLoad() async {
		await search.choicesTask?.value
		await search.summariesTask?.value
	}

	/// Test seam: waits for the most recently scheduled Register action.
	func waitForPendingRegisterAction() async {
		_ = await pendingRegisterActionTask?.value
	}
}
