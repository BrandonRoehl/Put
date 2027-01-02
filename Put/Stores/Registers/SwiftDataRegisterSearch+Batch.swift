import Foundation
import SwiftData

extension SwiftDataRegisterSearch {
	static let registerBatchSize = 100
	static let batchSummaryProperties = [
		"id", "registerBinID", "kindRawValue", "text", "sourceAppBundleID",
		"sourceAppName", "captureTime", "entryTime",
	]
	static let batchPayloadProperties =
		batchSummaryProperties + [
			"snapshotPayload", "localMetadataPayload",
		]

	private static var summaryFetchKeys: [PartialKeyPath<Register>] {
		[
			\.id, \.registerBinID, \.kindRawValue, \.text, \.sourceAppBundleID,
			\.sourceAppName, \.captureTime, \.entryTime,
		]
	}
	private static var payloadFetchKeys: [PartialKeyPath<Register>] {
		summaryFetchKeys + [\.snapshotPayload, \.localMetadataPayload]
	}

	/// Reads requested Register IDs whose owner is one of the accessible RegisterBins.
	///
	/// Each chunk uses a fresh actor-owned context and fetches only summary fields, or
	/// adds rich-text and file metadata payloads for the bounded rows that need a
	/// summary fallback. Image payloads are never requested.
	func registerBatch(
		for ids: [UUID],
		accessibleBoardIDs: Set<UUID>,
		includingSummaryPayloads: Bool
	) async throws -> [RegisterSnapshot] {
		try Task.checkCancellation()
		guard !ids.isEmpty, !accessibleBoardIDs.isEmpty else { return [] }
		var seen = Set<UUID>()
		let uniqueIDs = ids.filter { seen.insert($0).inserted }
		let optionalBoardIDs: [UUID?] = accessibleBoardIDs.map(Optional.some)
		var snapshots: [RegisterSnapshot] = []
		snapshots.reserveCapacity(uniqueIDs.count)

		for start in stride(
			from: 0,
			to: uniqueIDs.count,
			by: Self.registerBatchSize
		) {
			try Task.checkCancellation()
			let end = min(start + Self.registerBatchSize, uniqueIDs.count)
			let chunk = Array(uniqueIDs[start..<end])
			let context = ModelContext(container)
			var descriptor = FetchDescriptor<Register>(
				predicate: #Predicate<Register> { register in
					chunk.contains(register.id)
						&& optionalBoardIDs.contains(register.registerBinID)
				}
			)
			descriptor.propertiesToFetch =
				includingSummaryPayloads
				? Self.payloadFetchKeys : Self.summaryFetchKeys
			let models = try context.fetch(descriptor)
			fetchObserver?(
				RegisterFetchObservation(
					purpose: .registerBatch(
						includingSummaryPayloads: includingSummaryPayloads
					),
					properties: includingSummaryPayloads
						? Self.batchPayloadProperties
						: Self.batchSummaryProperties,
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
					accessibleBoardIDs.contains(owner)
				else {
					continue
				}
				snapshots.append(
					RegisterSnapshot(
						id: model.id,
						registerBinID: owner,
						kind: RegisterKind(rawValue: model.kindRawValue)
							?? .text,
						text: model.text,
						sourceAppBundleID: model.sourceAppBundleID,
						sourceAppName: model.sourceAppName,
						snapshotPayload: includingSummaryPayloads
							? model.snapshotPayload : nil,
						localMetadataPayload: includingSummaryPayloads
							? model.localMetadataPayload : nil,
						isSyncEligible: false,
						captureTime: model.captureTime,
						entryTime: model.entryTime,
						updatedAt: nil
					)
				)
			}
			try Task.checkCancellation()
		}
		try Task.checkCancellation()
		return snapshots
	}
}
