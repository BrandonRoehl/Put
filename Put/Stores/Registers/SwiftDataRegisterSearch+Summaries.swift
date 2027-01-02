import Foundation
import SwiftData

extension SwiftDataRegisterSearch {
	func summaries(
		onRegisterBins ids: [UUID],
		matching query: String,
		filters: SearchFilters? = nil,
		now: Date = Date(),
		calendar: Calendar = .current,
		cachedActive: [RegisterSummary]? = nil
	) async throws -> RegisterSummaryList {
		let registerBinIDs = deduplicatedRegisterBinIDs(ids)
		guard !registerBinIDs.isEmpty else {
			return RegisterSummaryList(active: [], visible: [])
		}
		try await prepare(query)
		let active =
			try cachedActive
			?? fetchOrderedSummaries(
				onRegisterBins: registerBinIDs,
				purpose: .summaries(query: query),
				matching: nil
			)
		guard !query.isEmpty || filters?.hasAdditionalFilters == true else {
			return RegisterSummaryList(active: active, visible: active)
		}
		try Task.checkCancellation()
		// Fetch lightweight rows in scope, adding the searchable-text predicate
		// only when there is text to match.
		let visible = try fetchOrderedSummaries(
			onRegisterBins: registerBinIDs,
			purpose: .summaries(query: query),
			matching: query.isEmpty ? nil : query,
			filters: filters,
			now: now,
			calendar: calendar
		)
		try Task.checkCancellation()
		return RegisterSummaryList(active: active, visible: visible)
	}

	private func fetchOrderedSummaries(
		onRegisterBins registerBinIDs: [UUID],
		purpose: RegisterFetchPurpose,
		matching query: String?,
		filters: SearchFilters? = nil,
		now: Date = Date(),
		calendar: Calendar = .current
	) throws -> [RegisterSummary] {
		try Task.checkCancellation()
		let predicate = summaryPredicate(
			onRegisterBins: registerBinIDs,
			matching: query
		)
		let isMultiRegisterBin = registerBinIDs.count > 1
		let activeFilters = filters.flatMap {
			$0.hasAdditionalFilters ? $0 : nil
		}
		// A fresh context prevents a partial summary fetch from sharing
		// registered model state with the storage predicate fetch.
		let context = ModelContext(container)
		var descriptor = FetchDescriptor<Register>(predicate: predicate)
		var fetchProperties: [PartialKeyPath<Register>] = [\.id, \.entryTime]
		var properties = ["id", "entryTime"]
		if isMultiRegisterBin {
			fetchProperties.append(\.registerBinID)
			properties.append("registerBinID")
		}
		if activeFilters != nil {
			fetchProperties.append(contentsOf: [
				\.kindRawValue, \.sourceAppBundleID, \.sourceAppName,
				\.captureTime,
			])
			properties.append(contentsOf: [
				"kindRawValue", "sourceAppBundleID", "sourceAppName",
				"captureTime",
			])
		}
		descriptor.propertiesToFetch = fetchProperties
		let models = try context.fetch(descriptor)
		fetchObserver?(
			RegisterFetchObservation(
				purpose: purpose,
				properties: properties,
				fetchLimit: descriptor.fetchLimit,
				resultCount: models.count
			)
		)
		try Task.checkCancellation()
		var rows: [(id: UUID, entryTime: Date?, registerBinID: UUID?)] = []
		rows.reserveCapacity(models.count)
		let singleRegisterBinID = registerBinIDs.first
		for (index, model) in models.enumerated() {
			if index % 64 == 0 {
				try Task.checkCancellation()
			}
			if let activeFilters {
				guard
					activeFilters.matches(
						kind: RegisterKind(rawValue: model.kindRawValue)
							?? .text,
						sourceAppBundleID: model.sourceAppBundleID,
						sourceAppName: model.sourceAppName,
						captureTime: model.captureTime,
						now: now,
						calendar: calendar
					)
				else {
					continue
				}
			}
			rows.append(
				(
					model.id,
					model.entryTime,
					isMultiRegisterBin
						? model.registerBinID : singleRegisterBinID
				)
			)
		}
		try Task.checkCancellation()
		if isMultiRegisterBin {
			let registerBinOrder = Dictionary(
				uniqueKeysWithValues: registerBinIDs.enumerated().map {
					($1, $0)
				}
			)
			rows.sort { lhs, rhs in
				StorageSnapshotSorting.multiRegisterBinRegisterOrder(
					lhsEntry: lhs.entryTime,
					lhsRegisterBinIndex: lhs.registerBinID.flatMap {
						registerBinOrder[$0]
					} ?? Int.max,
					lhsID: lhs.id,
					rhsEntry: rhs.entryTime,
					rhsRegisterBinIndex: rhs.registerBinID.flatMap {
						registerBinOrder[$0]
					} ?? Int.max,
					rhsID: rhs.id
				)
			}
		} else {
			rows.sort { lhs, rhs in
				StorageSnapshotSorting.registerEntryOrder(
					lhsEntry: lhs.entryTime,
					lhsID: lhs.id,
					rhsEntry: rhs.entryTime,
					rhsID: rhs.id
				)
			}
		}
		try Task.checkCancellation()
		return rows.map {
			RegisterSummary(
				id: $0.id,
				registerBinID: $0.registerBinID,
				entryTime: $0.entryTime
			)
		}
	}
}
