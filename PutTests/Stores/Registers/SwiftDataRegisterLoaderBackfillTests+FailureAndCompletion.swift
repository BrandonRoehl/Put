import Foundation
import SwiftData
import Testing

@testable import Put

extension SwiftDataRegisterLoaderBackfillTests {
	@Test func failedBackfillDoesNotMarkCompleteAndResumesFromSavedBatches()
		async throws
	{
		let store = try makeStore()
		let ids = try seedLegacyHistory(in: store, count: 5) {
			"Legacy Row \($0)"
		}
		let failure = OneShotBackfillFailure()
		let batches = BackfillBatchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: 2,
			searchTextBackfillObserver: { batch in
				batches.record(batch)
				if failure.takeFailure() {
					throw InjectedBackfillError.failed
				}
			}
		)

		var caught: Error?
		do {
			_ = try await loader.summaries(
				onRegisterBin: historyID,
				matching: "legacy"
			)
		} catch {
			caught = error
		}
		#expect(caught as? InjectedBackfillError == .failed)
		#expect(batches.batches.map(\.registerIDs.count) == [2])
		#expect(!(try SearchBackfillFixtures.hasCompletionMarker(in: store)))
		let failedRows = try SearchBackfillFixtures.persistedRegisters(
			of: store
		)
		#expect(failedRows.filter { $0.searchableText != nil }.count == 2)
		#expect(failedRows.filter { $0.searchableText == nil }.count == 3)
		let savedBefore = try SearchBackfillFixtures.searchableTextByID(
			of: store
		)

		let resumed = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "legacy"
		)
		#expect(resumed.visible.map(\.id) == Array(ids.reversed()))
		#expect(batches.batches.map(\.registerIDs.count) == [2, 2, 1])
		#expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
		let savedAfter = try SearchBackfillFixtures.searchableTextByID(
			of: store
		)
		for id in savedBefore.keys {
			#expect(savedAfter[id] == savedBefore[id])
		}
		#expect(savedAfter.count == ids.count)
	}

	@Test func emptyStoreCompletesWithoutLegacyWorkAndRepeatedCallsStayStable()
		async throws
	{
		let store = try makeStore()
		let batches = BackfillBatchRecorder()
		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: 2,
			searchTextBackfillObserver: { batches.record($0) },
			fetchObserver: { fetches.record($0) }
		)

		let unsearched = try await loader.summaries(
			onRegisterBin: historyID,
			matching: ""
		)
		#expect(unsearched.active.isEmpty)
		#expect(unsearched.visible.isEmpty)
		let searched = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "missing"
		)
		#expect(searched.active.isEmpty)
		#expect(searched.visible.isEmpty)
		#expect(batches.batches.isEmpty)
		#expect(
			fetches.observations(for: .backfillBatch)
				.allSatisfy { $0.resultCount == 0 && $0.fetchLimit == 2 }
		)
		#expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))

		let completedFetchCount = fetches.observations(for: .backfillBatch)
			.count
		_ = try await loader.summaries(onRegisterBin: historyID, matching: "")
		_ = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "missing"
		)
		#expect(
			fetches.observations(for: .backfillBatch).count
				== completedFetchCount
		)

		let reopenedFetches = RegisterFetchRecorder()
		let reopened = SwiftDataRegisterLoader(
			container: store.container,
			fetchObserver: { reopenedFetches.record($0) }
		)
		let reopenedResult = try await reopened.summaries(
			onRegisterBin: historyID,
			matching: "missing"
		)
		#expect(reopenedResult.active.isEmpty)
		#expect(reopenedFetches.observations(for: .backfillBatch).isEmpty)
	}
}
