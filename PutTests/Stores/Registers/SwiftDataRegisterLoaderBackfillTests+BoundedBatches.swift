import Foundation
import SwiftData
import Testing

@testable import Put

extension SwiftDataRegisterLoaderBackfillTests {
	@Test func unsearchedSummariesReturnBeforeBoundedBackfillCompletes()
		async throws
	{
		let store = try makeStore()
		let ids = try seedLegacyHistory(in: store, count: 5) {
			"Legacy Row \($0)"
		}
		let gate = BackfillGate()
		let batches = BackfillBatchRecorder()
		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: 2,
			searchTextBackfillObserver: { batch in
				batches.record(batch)
				if batch.index == 1 {
					try await gate.pause()
				}
			},
			fetchObserver: { fetches.record($0) }
		)

		let summaryTask = Task {
			try await loader.summaries(onRegisterBin: historyID, matching: "")
		}
		await gate.waitUntilEntered()
		// If unsearched summaries awaited migration, cancelling while the gate is
		// held would surface CancellationError instead of an ordered identity list.
		summaryTask.cancel()
		let summaries = try await summaryTask.value

		#expect(summaries.active.map(\.id) == Array(ids.reversed()))
		#expect(summaries.visible == summaries.active)
		#expect(batches.batches.map(\.registerIDs.count) == [2])
		#expect(!(try SearchBackfillFixtures.hasCompletionMarker(in: store)))
		let pausedRows = try SearchBackfillFixtures.persistedRegisters(
			of: store
		)
		#expect(pausedRows.filter { $0.searchableText == nil }.count == 3)
		let unsearchedFetch = try #require(
			summaryObservation(fetches.observations, query: "")
		)
		#expect(unsearchedFetch.properties == ["id", "entryTime"])
		#expect(unsearchedFetch.properties?.contains("searchableText") == false)
		#expect(
			unsearchedFetch.properties?.contains("snapshotPayload") == false
		)

		await gate.release()
		let completed = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "legacy row 4"
		)
		#expect(completed.visible.map(\.id) == [ids[4]])
		#expect(batches.batches.map(\.registerIDs.count) == [2, 2, 1])
		#expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
		#expect(
			try SearchBackfillFixtures.persistedRegisters(of: store)
				.allSatisfy { $0.searchableText != nil }
		)
	}

	@Test
	func backfillUsesBoundedSavedBatchesAndCompletesOnlyAfterAllRowsSucceed()
		async throws
	{
		let store = try makeStore()
		let ids = try seedLegacyHistory(in: store, count: 5) {
			"Legacy Row \($0)"
		}
		let batches = BackfillBatchRecorder()
		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: 2,
			searchTextBackfillObserver: { batches.record($0) },
			fetchObserver: { fetches.record($0) }
		)

		let result = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "legacy row 3"
		)

		#expect(result.active.map(\.id) == Array(ids.reversed()))
		#expect(result.visible.map(\.id) == [ids[3]])
		#expect(batches.batches.map(\.registerIDs.count) == [2, 2, 1])
		#expect(Set(batches.batches.flatMap(\.registerIDs)) == Set(ids))
		let batchFetches = fetches.observations(for: .backfillBatch)
		#expect(!batchFetches.isEmpty)
		#expect(batchFetches.allSatisfy { $0.fetchLimit == 2 })
		#expect(batchFetches.allSatisfy { $0.resultCount <= 2 })
		#expect(batchFetches.map(\.resultCount) == [2, 2, 1, 0])
		#expect(
			batchFetches.allSatisfy { observation in
				observation.properties?.contains("snapshotPayload") == true
					&& observation.properties?.contains("localMetadataPayload")
						== true
					&& observation.properties?.contains("localPayload") == false
			}
		)
		let searchedFetch = try #require(
			summaryObservation(fetches.observations, query: "legacy row 3")
		)
		#expect(searchedFetch.properties == ["id", "entryTime"])
		let searchedFetches = fetches.observations.filter {
			if case .summaries(let query) = $0.purpose {
				return query == "legacy row 3"
			}
			return false
		}
		#expect(
			searchedFetches.allSatisfy { $0.properties == ["id", "entryTime"] }
		)
		#expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
		#expect(
			try SearchBackfillFixtures.persistedRegisters(of: store)
				.allSatisfy { $0.searchableText != nil }
		)

		let completedBatchCount = batches.batches.count
		let completedFetchCount = batchFetches.count
		_ = try await loader.summaries(onRegisterBin: historyID, matching: "")
		_ = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "legacy row 3"
		)
		#expect(batches.batches.count == completedBatchCount)
		#expect(
			fetches.observations(for: .backfillBatch).count
				== completedFetchCount
		)

		let secondFetches = RegisterFetchRecorder()
		let secondLoader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: 2,
			fetchObserver: { secondFetches.record($0) }
		)
		let secondResult = try await secondLoader.summaries(
			onRegisterBin: historyID,
			matching: "legacy row 3"
		)
		#expect(secondResult.visible.map(\.id) == [ids[3]])
		#expect(secondFetches.observations(for: .backfillBatch).isEmpty)
	}
}
