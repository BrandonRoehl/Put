import Foundation

extension OverlayStore {
	func loadedRegister(for id: UUID) -> LoadedRegister? {
		guard isPresented, let loaded = loadedRegisters[id],
			isRegisterAccessible(loaded.snapshot)
		else { return nil }
		return loaded
	}

	func isRegisterAccessible(_ snapshot: RegisterSnapshot) -> Bool {
		isRegisterBinAccessible(
			snapshot.registerBinID ?? RegisterBinIdentifiers.clipboardHistory
		)
	}

	func isVisibleRegister(_ id: UUID) -> Bool {
		guard let index = visibleRegisterIndices[id] else { return false }
		return visibleRegisterOwner(at: index).map(isRegisterBinAccessible)
			?? true
	}

	func visibleRegisterOwner(at index: Int) -> UUID? {
		visibleRegisterSummaries[index].registerBinID
			?? (displayedScope.count == 1 ? displayedScope.first : nil)
	}

	func updateViewportGeometry(offset: CGFloat, width: CGFloat) {
		viewportGeometry = (offset, width)
	}

	/// Register indices intersecting the current viewport, clamped to active summaries.
	var visibleRegisterIndexRange: Range<Int> {
		clampedRange(
			for: visibleIndexRange,
			count: visibleRegisterSummaries.count
		)
	}

	/// Visible Register indices plus bounded adjacent overscan, clamped to active summaries.
	var preparedRegisterIndexRange: Range<Int> {
		RegisterStripViewport.preparedRange(
			for: visibleIndexRange,
			registerCount: visibleRegisterSummaries.count
		)
	}

	/// Reports the Register indices intersecting the strip's visible viewport.
	func setVisibleRange(_ range: Range<Int>) async {
		guard isPresented, !Task.isCancelled else { return }
		visibleIndexRange = range
		if isPreparingVisibleRegisters {
			retainDisplayedViewport()
			return
		}
		await loadSnapshotsForVisibleRangeIfNeeded()
	}

	func retainDisplayedViewport() {
		let visibleIDs = Set(
			visibleRegisterSummaries[visibleRegisterIndexRange].map(\.id)
		)
		loadedRegisters = loadedRegisters.filter { visibleIDs.contains($0.key) }
	}

	func loadSnapshotsForVisibleRangeIfNeeded(
		skipping attemptedIDs: Set<UUID> = []
	) async {
		guard isRegisterBinAccessible(activeRegisterBinID) else { return }
		viewportLoadGeneration += 1
		let viewportGeneration = viewportLoadGeneration
		let dataGeneration = registerDataGeneration
		let registerBinID = activeRegisterBinID

		while !Task.isCancelled {
			let ids = currentPreparedIDs()
			let idSet = Set(ids)
			loadedRegisters = loadedRegisters.filter { idSet.contains($0.key) }
			for request in viewportRequests.values
			where request.dataGeneration != dataGeneration
				|| Set(request.ids).isDisjoint(with: idSet)
			{
				request.task.cancel()
			}

			let missingIDs = ids.filter {
				loadedRegisters[$0] == nil && !attemptedIDs.contains($0)
			}
			guard !missingIDs.isEmpty else { return }
			let reusedRequestIDs = Set(
				missingIDs.compactMap { inFlightViewportRequests[$0] }
			)
			let newIDs = missingIDs.filter {
				inFlightViewportRequests[$0] == nil
			}
			if !newIDs.isEmpty {
				startViewportRequest(
					ids: newIDs,
					dataGeneration: dataGeneration,
					loader: loader
				)
			}

			var requests: [Int: ViewportLoadRequest] = [:]
			for id in missingIDs {
				guard let requestID = inFlightViewportRequests[id],
					let request = viewportRequests[requestID]
				else { continue }
				requests[requestID] = request
			}
			guard !requests.isEmpty else { return }

			var shouldRetry = false
			for request in requests.values.sorted(by: { $0.id < $1.id }) {
				if reusedRequestIDs.contains(request.id) {
					viewportRequestReuseObserver?(
						ViewportRequestReuse(
							requestID: request.id,
							ids: request.ids
						)
					)
				}
				guard viewportGeneration == viewportLoadGeneration,
					dataGeneration == registerDataGeneration,
					registerBinID == activeRegisterBinID,
					isRegisterBinAccessible(registerBinID)
				else {
					return
				}
				let outcome = await request.task.value
				guard viewportGeneration == viewportLoadGeneration,
					dataGeneration == registerDataGeneration,
					registerBinID == activeRegisterBinID,
					isRegisterBinAccessible(registerBinID)
				else {
					return
				}
				guard request.dataGeneration == dataGeneration else {
					if case .failed = outcome {} else { shouldRetry = true }
					continue
				}
				switch outcome {
				case .loaded(let loaded):
					let currentIDs = Set(currentPreparedIDs())
					for item in loaded
					where currentIDs.contains(item.snapshot.id)
						&& isRegisterAccessible(item.snapshot)
					{
						loadedRegisters[item.snapshot.id] = item
					}
				case .cancelled:
					let currentIDs = Set(currentPreparedIDs())
					let stillNeeded = currentIDs.contains { id in
						request.ids.contains(id) && loadedRegisters[id] == nil
					}
					if stillNeeded {
						shouldRetry = true
					}
				case .failed:
					break
				}
			}
			guard shouldRetry else { return }
		}
	}

	private func currentPreparedIDs() -> [UUID] {
		preparedRegisterIndexRange.map { visibleRegisterSummaries[$0].id }
	}

	func clampedRange(for range: Range<Int>, count: Int) -> Range<Int> {
		guard count > 0 else { return 0..<0 }
		let lower = min(max(range.lowerBound, 0), count)
		let upper = min(max(range.upperBound, lower), count)
		return lower..<upper
	}
}
