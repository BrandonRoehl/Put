import Foundation

extension LocalRegisterLoader {
	func summaries(
		onRegisterBin registerBinID: UUID,
		matching query: String
	) async throws -> RegisterSummaryList {
		try await summaries(onRegisterBins: [registerBinID], matching: query)
	}

	func summaries(
		onRegisterBins registerBinIDs: [UUID],
		matching query: String
	) async throws -> RegisterSummaryList {
		try await summariesWithOptionalFilters(
			onRegisterBins: registerBinIDs,
			matching: query,
			filters: nil,
			now: Date(),
			calendar: .current
		)
	}

	func summaries(
		onRegisterBins registerBinIDs: [UUID],
		matching query: String,
		filters: SearchFilters,
		now: Date,
		calendar: Calendar,
		cachedActive: [RegisterSummary]? = nil
	) async throws -> RegisterSummaryList {
		try await summariesWithOptionalFilters(
			onRegisterBins: registerBinIDs,
			matching: query,
			filters: filters,
			now: now,
			calendar: calendar,
			cachedActive: cachedActive
		)
	}

	private func summariesWithOptionalFilters(
		onRegisterBins registerBinIDs: [UUID],
		matching query: String,
		filters: SearchFilters?,
		now: Date,
		calendar: Calendar,
		cachedActive: [RegisterSummary]? = nil
	) async throws -> RegisterSummaryList {
		try Task.checkCancellation()
		let boards = deduplicated(registerBinIDs)
		guard !boards.isEmpty else {
			return RegisterSummaryList(active: [], visible: [])
		}
		summaryCount += 1
		try await onRequest?(
			.summaries(
				index: summaryCount,
				registerBinID: boards[0],
				query: query
			)
		)
		try Task.checkCancellation()
		let active =
			cachedActive
			?? orderedSnapshots(onRegisterBins: boards).map { snapshot in
				RegisterSummary(
					id: snapshot.id,
					registerBinID: snapshot.registerBinID,
					entryTime: snapshot.entryTime
				)
			}
		guard !query.isEmpty || filters?.hasAdditionalFilters == true else {
			return RegisterSummaryList(active: active, visible: active)
		}
		try Task.checkCancellation()
		let visible = active.compactMap { summary -> RegisterSummary? in
			guard let snapshot = snapshots[summary.id],
				snapshot.matchesSearch(query)
			else {
				return nil
			}
			let matchesFilters =
				filters.map {
					$0.matches(snapshot, now: now, calendar: calendar)
				} ?? true
			guard matchesFilters else { return nil }
			return summary
		}
		try Task.checkCancellation()
		return RegisterSummaryList(active: active, visible: visible)
	}
}
