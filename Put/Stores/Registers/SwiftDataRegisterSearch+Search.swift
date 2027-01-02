import Foundation
import SwiftData

extension SwiftDataRegisterSearch {
	static let previewBatchSize = 100

	func sourceApps(
		onRegisterBins registerBinIDs: [UUID]
	) async throws -> [SearchSourceAppOption] {
		try Task.checkCancellation()
		let boards = deduplicatedRegisterBinIDs(registerBinIDs)
		guard !boards.isEmpty else { return [] }
		let optionalRegisterBinIDs: [UUID?] = boards.map(Optional.some)
		let predicate = #Predicate<Register> { register in
			optionalRegisterBinIDs.contains(register.registerBinID)
		}
		let context = ModelContext(container)
		var descriptor = FetchDescriptor<Register>(predicate: predicate)
		descriptor.propertiesToFetch = [\.sourceAppBundleID, \.sourceAppName]
		let models = try context.fetch(descriptor)
		fetchObserver?(
			RegisterFetchObservation(
				purpose: .sourceApps,
				properties: ["sourceAppBundleID", "sourceAppName"],
				fetchLimit: descriptor.fetchLimit,
				resultCount: models.count
			)
		)
		try Task.checkCancellation()
		var namesByID: [SourceAppFilterID: String] = [:]
		for (index, model) in models.enumerated() {
			if index % 64 == 0 {
				try Task.checkCancellation()
			}
			SearchSourceAppOption.merge(
				bundleID: model.sourceAppBundleID,
				sourceAppName: model.sourceAppName,
				into: &namesByID
			)
		}
		try Task.checkCancellation()
		return SearchSourceAppOption.sorted(namesByID)
	}

	/// External consumers need preview fields, never full pasteboard payloads.
	/// Bounded requests first read lightweight ordering rows, then load preview
	/// fields only for the winning IDs in explicit winner order.
	func matches(_ request: RegisterSearchRequest) async throws
		-> [RegisterSnapshot]
	{
		guard !request.boardIDs.isEmpty, request.limit > 0 else { return [] }
		let query = request.query
		try await prepare(query)
		try Task.checkCancellation()
		let predicate = summaryPredicate(
			onRegisterBins: Array(request.boardIDs),
			matching: query.isEmpty ? nil : query,
			kind: request.kind
		)
		let winners = try selectWinners(
			predicate: predicate,
			request: request,
			query: query
		)
		guard !winners.isEmpty else { return [] }
		try Task.checkCancellation()
		return try previewSnapshots(
			for: winners,
			request: request,
			query: query
		)
	}

	private func selectWinners(
		predicate: Predicate<Register>,
		request: RegisterSearchRequest,
		query: String
	) throws -> [RegisterSearchRow] {
		try Task.checkCancellation()
		let context = ModelContext(container)
		var descriptor = FetchDescriptor<Register>(predicate: predicate)
		descriptor.propertiesToFetch = [\.id, \.registerBinID, \.entryTime]
		let models = try context.fetch(descriptor)
		fetchObserver?(
			RegisterFetchObservation(
				purpose: .searchOrdering(query: query),
				properties: ["id", "registerBinID", "entryTime"],
				fetchLimit: descriptor.fetchLimit,
				resultCount: models.count
			)
		)
		try Task.checkCancellation()
		var rows: [RegisterSearchRow] = []
		rows.reserveCapacity(models.count)
		for (index, model) in models.enumerated() {
			if index % 64 == 0 {
				try Task.checkCancellation()
			}
			guard let owner = model.registerBinID,
				request.boardIDs.contains(owner)
			else {
				continue
			}
			rows.append(
				RegisterSearchRow(
					id: model.id,
					registerBinID: owner,
					entryTime: model.entryTime
				)
			)
		}
		try Task.checkCancellation()
		rows.sort(by: request.precedes)
		try Task.checkCancellation()
		return Array(rows.prefix(request.limit))
	}

	private func previewSnapshots(
		for winners: [RegisterSearchRow],
		request: RegisterSearchRequest,
		query: String
	) throws -> [RegisterSnapshot] {
		var snapshotsByID: [UUID: RegisterSnapshot] = [:]
		snapshotsByID.reserveCapacity(winners.count)
		for start in stride(
			from: 0,
			to: winners.count,
			by: Self.previewBatchSize
		) {
			try Task.checkCancellation()
			let end = min(start + Self.previewBatchSize, winners.count)
			let ids = winners[start..<end].map(\.id)
			let context = ModelContext(container)
			var descriptor = FetchDescriptor<Register>(
				predicate: #Predicate<Register> { register in
					ids.contains(register.id)
				}
			)
			descriptor.propertiesToFetch = [
				\.id, \.registerBinID, \.kindRawValue, \.text,
				\.sourceAppBundleID, \.sourceAppName, \.captureTime,
				\.entryTime,
			]
			let models = try context.fetch(descriptor)
			fetchObserver?(
				RegisterFetchObservation(
					purpose: .searchPreview(query: query),
					properties: [
						"id", "registerBinID", "kindRawValue", "text",
						"sourceAppBundleID", "sourceAppName", "captureTime",
						"entryTime",
					],
					fetchLimit: descriptor.fetchLimit,
					resultCount: models.count
				)
			)
			try Task.checkCancellation()
			for (index, model) in models.enumerated() {
				if index % 64 == 0 {
					try Task.checkCancellation()
				}
				guard let owner = model.registerBinID,
					request.boardIDs.contains(owner)
				else {
					continue
				}
				snapshotsByID[model.id] = RegisterSnapshot(
					id: model.id,
					registerBinID: owner,
					kind: RegisterKind(rawValue: model.kindRawValue) ?? .text,
					text: model.text,
					sourceAppBundleID: model.sourceAppBundleID,
					sourceAppName: model.sourceAppName,
					isSyncEligible: false,
					captureTime: model.captureTime,
					entryTime: model.entryTime,
					updatedAt: nil
				)
			}
		}
		try Task.checkCancellation()
		return winners.compactMap { snapshotsByID[$0.id] }
	}
}
