import Foundation

extension SwiftDataPutStore {
	func registers(
		for ids: [UUID],
		accessibleBoardIDs: Set<UUID>,
		includingSummaryPayloads: Bool
	) async throws -> [RegisterSnapshot] {
		try await search.registerBatch(
			for: ids,
			accessibleBoardIDs: accessibleBoardIDs,
			includingSummaryPayloads: includingSummaryPayloads
		)
	}
}
