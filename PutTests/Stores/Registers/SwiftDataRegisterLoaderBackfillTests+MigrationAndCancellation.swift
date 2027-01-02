import Foundation
import SwiftData
import Testing

@testable import Put

extension SwiftDataRegisterLoaderBackfillTests {
	@Test
	func searchDuringMigrationWaitsForRemainingLegacyRowsAndPreservesMatching()
		async throws
	{
		let store = try makeStore()
		let otherBoard = try store.createRegisterBin(
			name: "Other",
			color: .blue,
			at: base
		)
		let legacyIDs = try seedLegacyHistory(in: store, count: 5) { index in
			index == 0 ? "Café Legacy First" : "Cafe Legacy \(index)"
		}
		let otherID = UUID()
		try SearchBackfillFixtures.insertLegacy(
			into: store,
			id: otherID,
			registerBinID: otherBoard.id,
			text: "Other Board Café Legacy",
			entryTime: base.addingTimeInterval(20),
			searchableText: nil
		)
		try store.context.save()
		let currentID = UUID()
		try store.saveRegister(
			RegisterSnapshot(
				id: currentID,
				registerBinID: historyID,
				kind: .text,
				text: "CAFÉ Current",
				sourceAppName: "Notes",
				isSyncEligible: true,
				captureTime: base.addingTimeInterval(10),
				entryTime: base.addingTimeInterval(10),
				updatedAt: base.addingTimeInterval(10)
			)
		)

		let gate = BackfillGate()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: 2,
			searchTextBackfillObserver: { batch in
				if batch.index == 1 {
					try await gate.pause()
				}
			}
		)
		let searchTask = Task {
			try await loader.summaries(
				onRegisterBin: historyID,
				matching: "cafe"
			)
		}
		await gate.waitUntilEntered()
		await gate.release()
		let result = try await searchTask.value

		#expect(
			result.visible.map(\.id) == [currentID]
				+ Array(legacyIDs.reversed())
		)
		#expect(
			result.active.map(\.id) == [currentID] + Array(legacyIDs.reversed())
		)
		#expect(!result.visible.contains { $0.id == otherID })
		#expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
	}

	@Test
	func
		cancelledBackfillStopsBetweenBatchesAndResumesWithoutCorruptingSavedRows()
		async throws
	{
		let store = try makeStore()
		let ids = try seedLegacyHistory(in: store, count: 5) {
			"Legacy Row \($0)"
		}
		let gate = BackfillGate()
		let batches = BackfillBatchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: 2,
			searchTextBackfillObserver: { batch in
				batches.record(batch)
				if batch.index == 1 {
					try await gate.pause()
				}
			}
		)

		let searchTask = Task {
			try await loader.summaries(
				onRegisterBin: historyID,
				matching: "legacy"
			)
		}
		await gate.waitUntilEntered()
		searchTask.cancel()
		var cancellation: Error?
		do {
			_ = try await searchTask.value
		} catch {
			cancellation = error
		}
		#expect(cancellation is CancellationError)
		#expect(batches.batches.map(\.registerIDs.count) == [2])
		#expect(!(try SearchBackfillFixtures.hasCompletionMarker(in: store)))
		let cancelledRows = try SearchBackfillFixtures.persistedRegisters(
			of: store
		)
		#expect(cancelledRows.filter { $0.searchableText != nil }.count == 2)
		#expect(cancelledRows.filter { $0.searchableText == nil }.count == 3)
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
}
