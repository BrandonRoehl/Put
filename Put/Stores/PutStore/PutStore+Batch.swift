import Foundation

extension PutStore {
	/// Bounded fallback for test doubles without a bulk read. Production
	/// `SwiftDataPutStore` implements the protocol requirement with an
	/// actor-owned batched fetch.
	func registers(
		for ids: [UUID],
		accessibleBoardIDs: Set<UUID>,
		includingSummaryPayloads: Bool
	) async throws -> [RegisterSnapshot] {
		try Task.checkCancellation()
		guard !ids.isEmpty, !accessibleBoardIDs.isEmpty else { return [] }
		var seen = Set<UUID>()
		var rows: [RegisterSnapshot] = []
		for id in ids where seen.insert(id).inserted {
			try Task.checkCancellation()
			guard let register = try register(id: id),
				let owner = register.registerBinID,
				accessibleBoardIDs.contains(owner)
			else {
				continue
			}
			rows.append(
				includingSummaryPayloads
					? register : register.summaryFieldsOnly
			)
		}
		return rows
	}
}
