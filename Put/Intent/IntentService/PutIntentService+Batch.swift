import Foundation

extension PutIntentService {
	/// Resolves accessible Registers for stable IDs in first-requested order.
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
		accessibleIDs = refreshedAccessibleIDs
		let summariesByID = Self.rowsByID(
			summaryRows.map(\.summaryFieldsOnly),
			accessibleIDs: accessibleIDs
		)
		let orderedSummaries = orderedIDs.compactMap { summariesByID[$0] }
		guard !orderedSummaries.isEmpty else { return [] }
		let payloadIDs =
			orderedSummaries
			.filter(Self.needsSummaryPayload)
			.map(\.id)
		guard !payloadIDs.isEmpty else { return orderedSummaries }

		let payloadRows = try await batchRead(
			ids: payloadIDs,
			accessibleIDs: accessibleIDs,
			includingSummaryPayloads: true
		)
		try Task.checkCancellation()
		guard let finalAccessibleIDs = try revalidatedAccessibleIDs() else {
			return []
		}
		accessibleIDs = finalAccessibleIDs
		let payloadsByID = Self.rowsByID(
			payloadRows,
			accessibleIDs: accessibleIDs
		)
		let payloadIDSet = Set(payloadIDs)
		return orderedSummaries.compactMap { summary in
			guard let owner = summary.registerBinID,
				accessibleIDs.contains(owner)
			else {
				return nil
			}
			guard payloadIDSet.contains(summary.id) else { return summary }
			guard let payload = payloadsByID[summary.id] else { return nil }
			var merged = summary
			merged.snapshotPayload = payload.snapshotPayload
			merged.localMetadataPayload = payload.localMetadataPayload
			return merged
		}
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

	private static func rowsByID(
		_ rows: [RegisterSnapshot],
		accessibleIDs: Set<UUID>
	) -> [UUID: RegisterSnapshot] {
		var byID: [UUID: RegisterSnapshot] = [:]
		byID.reserveCapacity(rows.count)
		for row in rows {
			guard let owner = row.registerBinID,
				accessibleIDs.contains(owner)
			else {
				continue
			}
			byID[row.id] = row
		}
		return byID
	}

	private static func needsSummaryPayload(_ register: RegisterSnapshot)
		-> Bool
	{
		guard register.kind != .image else { return false }
		let text =
			register.text?.trimmingCharacters(in: .whitespacesAndNewlines)
			?? ""
		return text.isEmpty
	}
}
