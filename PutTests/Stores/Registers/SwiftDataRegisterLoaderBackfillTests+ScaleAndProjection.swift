import Foundation
import SwiftData
import Testing

@testable import Put

extension SwiftDataRegisterLoaderBackfillTests {
	@Test
	func
		largeLegacyStoreUsesBoundedBatchRequestsWithoutWholeStoreMaterialization()
		async throws
	{
		let store = try makeStore()
		let count = 205
		let batchSize = 25
		let ids = try seedLegacyHistory(in: store, count: count) {
			"Legacy Row \($0)"
		}
		let batches = BackfillBatchRecorder()
		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: batchSize,
			searchTextBackfillObserver: { batches.record($0) },
			fetchObserver: { fetches.record($0) }
		)

		let unsearched = try await loader.summaries(
			onRegisterBin: historyID,
			matching: ""
		)
		#expect(unsearched.active.map(\.id) == Array(ids.reversed()))
		let unsearchedFetch = try #require(
			summaryObservation(fetches.observations, query: "")
		)
		#expect(unsearchedFetch.properties == ["id", "entryTime"])
		#expect(
			unsearchedFetch.properties?.contains("snapshotPayload") == false
		)

		let result = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "legacy row 204"
		)
		#expect(result.visible.map(\.id) == [ids[204]])
		#expect(
			batches.batches.map(\.registerIDs.count) == Array(
				repeating: 25,
				count: 8
			) + [5]
		)
		#expect(Set(batches.batches.flatMap(\.registerIDs)) == Set(ids))
		let batchFetches = fetches.observations(for: .backfillBatch)
		#expect(batchFetches.allSatisfy { $0.fetchLimit == batchSize })
		#expect(batchFetches.allSatisfy { $0.resultCount <= batchSize })
		#expect(
			batchFetches.map(\.resultCount)
				== Array(repeating: 25, count: 8) + [5, 0]
		)
		#expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
		#expect(
			try SearchBackfillFixtures.persistedRegisters(of: store)
				.allSatisfy { $0.searchableText != nil }
		)
	}

	@Test func backfillLeavesCloudKitProjectionSnapshotUnchanged() async throws
	{
		let store = try makeStore()
		try StorageFixtures.seed(store)
		let legacyID = UUID()
		try SearchBackfillFixtures.insertLegacy(
			into: store,
			id: legacyID,
			text: "Legacy Eligible Row",
			entryTime: base.addingTimeInterval(100)
		)
		try store.context.save()
		let before = try SwiftDataPutStore(container: store.container)
			.projectionSnapshot()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: 2
		)

		let result = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "legacy eligible"
		)

		#expect(result.visible.map(\.id) == [legacyID])
		#expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
		let after = try SwiftDataPutStore(container: store.container)
			.projectionSnapshot()
		#expect(after.registerBins == before.registerBins)
		#expect(after.registers == before.registers)
		#expect(after.historyCapacity == before.historyCapacity)
		#expect(
			after.historyCapacityUpdatedAt == before.historyCapacityUpdatedAt
		)
		#expect(after == before)
		let projectionRegister = try #require(
			ProjectionSchema.schema.entities.first {
				$0.name == "ProjectedRegister"
			}
		)
		#expect(projectionRegister.attributesByName["searchableText"] == nil)
	}
}
