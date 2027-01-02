import Foundation

extension PutIntentService {
	/// Returns preview-only rows in first-requested order. Text is a bounded
	/// entity summary and must never be used to restore a Register.
	///
	/// Input IDs are deduplicated in first-occurrence order. Accessible RegisterBins
	/// are resolved once per validation phase and access is rechecked after each
	/// suspension. Rich-text and file-summary payloads are fetched only in a bounded
	/// second batch for rows whose stored text cannot supply the entity summary.
	func accessibleRegisters(for ids: [UUID]) async throws -> [RegisterSnapshot]
	{
		try Task.checkCancellation()
		let orderedIDs = Self.deduplicatedRegisterIDs(ids)
		guard !orderedIDs.isEmpty else { return [] }
		// Any saved move or deletion can invalidate a previously fetched owner.
		while true {
			try Task.checkCancellation()
			let revision = store.projectionRevision
			let rows = try await readAccessibleBatch(orderedIDs)
			guard store.projectionRevision == revision else { continue }
			return rows
		}
	}

	private func readAccessibleBatch(_ orderedIDs: [UUID]) async throws
		-> [RegisterSnapshot]
	{
		guard var accessibleIDs = try revalidatedAccessibleIDs() else {
			return []
		}

		let summaryRows = try await batchRead(
			ids: orderedIDs,
			accessibleIDs: accessibleIDs,
			includingSummaryPayloads: false
		)
		try Task.checkCancellation()
		guard let refreshedAccessibleIDs = try revalidatedAccessibleIDs()
		else { return [] }
		accessibleIDs.formIntersection(refreshedAccessibleIDs)
		var byID = try await Self.prepareSummaries(
			summaryRows,
			resolveFallback: false
		)
		let payloadIDs = orderedIDs.filter { id in
			guard let row = byID[id], let owner = row.registerBinID,
				accessibleIDs.contains(owner), row.kind != .image
			else { return false }
			return row.text == nil
		}

		// Reduce each payload batch to preview text before fetching the next.
		let batchSize = SwiftDataRegisterSearch.registerBatchSize
		for start in stride(from: 0, to: payloadIDs.count, by: batchSize) {
			try Task.checkCancellation()
			guard let current = try revalidatedAccessibleIDs() else {
				return []
			}
			accessibleIDs.formIntersection(current)
			let chunk = Array(
				payloadIDs[start..<min(start + batchSize, payloadIDs.count)]
			)
			let payloads = try await batchRead(
				ids: chunk,
				accessibleIDs: accessibleIDs,
				includingSummaryPayloads: true
			)
			let prepared = try await Self.prepareSummaries(
				payloads,
				resolveFallback: true
			)
			for id in chunk { byID[id] = prepared[id] }
		}
		try Task.checkCancellation()
		guard let final = try revalidatedAccessibleIDs() else { return [] }
		return orderedIDs.compactMap { id in
			guard let row = byID[id], let owner = row.registerBinID,
				final.contains(owner), accessibleIDs.contains(owner)
			else { return nil }
			return row
		}
	}

	@concurrent
	private static func prepareSummaries(
		_ rows: [RegisterSnapshot],
		resolveFallback: Bool
	) async throws -> [UUID: RegisterSnapshot] {
		var result: [UUID: RegisterSnapshot] = [:]
		for row in rows {
			try Task.checkCancellation()
			var preview = row.summaryFieldsOnly
			preview.text =
				resolveFallback
				? RegisterEntity.summaryText(for: row)
				: row.text.flatMap(RegisterEntity.compactSummary)
			result[row.id] = preview
		}
		return result
	}

	private func revalidatedAccessibleIDs() throws -> Set<UUID>? {
		let ids = Set(try accessibleRegisterBins().map(\.id))
		return ids.isEmpty ? nil : ids
	}

	private func batchRead(
		ids: [UUID],
		accessibleIDs: Set<UUID>,
		includingSummaryPayloads: Bool
	) async throws -> [RegisterSnapshot] {
		do {
			return try await store.registers(
				for: ids,
				accessibleBoardIDs: accessibleIDs,
				includingSummaryPayloads: includingSummaryPayloads
			)
		} catch is CancellationError {
			throw CancellationError()
		} catch let error as PutIntentError {
			throw error
		} catch {
			throw PutIntentError.storageFailure
		}
	}

	private static func deduplicatedRegisterIDs(_ ids: [UUID]) -> [UUID] {
		var seen = Set<UUID>()
		return ids.filter { seen.insert($0).inserted }
	}
}
