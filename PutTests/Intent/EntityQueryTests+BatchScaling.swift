import Foundation
import Testing

@testable import Put

extension EntityQueryTests {
	@Test
	func countedBatchLookupScalesForOneManyAndRepeatedIdentifiers()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let history = RegisterBinIdentifiers.clipboardHistory
		let access = FakeRegisterBinAccess()
		var ids: [UUID] = []
		for index in 0..<6 {
			let id = UUID()
			ids.append(id)
			try IntentFixtures.saveRegister(
				in: store,
				id: id,
				on: history,
				text: "Item \(index)",
				entryTime: IntentFixtures.baseTime.addingTimeInterval(
					Double(index)
				)
			)
		}
		let counting = CountingBatchPutStore(base: store)
		let query = RegisterEntityQuery(
			intentService: PutIntentService(store: counting, access: access)
		)

		let empty = try await query.entities(for: [])
		#expect(empty.isEmpty)
		#expect(counting.batchRequests.isEmpty)
		#expect(counting.individualReads.isEmpty)

		let one = try await query.entities(for: [ids[2]])
		#expect(one.map(\.id) == [ids[2]])
		#expect(counting.individualReads.isEmpty)
		#expect(counting.batchRequests.count == 1)
		#expect(counting.batchRequests.first?.ids == [ids[2]])
		#expect(
			counting.batchRequests.first?.includingSummaryPayloads == false
		)

		let manyInput = [ids[4], ids[1], ids[5], ids[0], ids[3], ids[2]]
		let many = try await query.entities(for: manyInput)
		#expect(many.map(\.id) == manyInput)
		#expect(counting.individualReads.isEmpty)
		#expect(counting.batchRequests.count == 2)
		#expect(counting.batchRequests.last?.ids == manyInput)

		let missingID = UUID()
		let repeatedInput = [ids[5], missingID, ids[2], ids[5], ids[2]]
		let repeated = try await query.entities(for: repeatedInput)
		#expect(repeated.map(\.id) == [ids[5], ids[2]])
		#expect(counting.individualReads.isEmpty)
		#expect(counting.batchRequests.count == 3)
		#expect(
			counting.batchRequests.last?.ids == [ids[5], missingID, ids[2]]
		)
	}
}

extension EntityQueryTests {
	@Test
	func largeIdentifierListReadsInBoundedChunksAndPreservesRequestedOrder()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let history = RegisterBinIdentifiers.clipboardHistory
		var ids: [UUID] = []
		ids.reserveCapacity(205)
		for index in 0..<205 {
			let id = UUID()
			ids.append(id)
			ExternalRegisterSearchTestSupport.insert(
				into: store,
				id: id,
				boardID: history,
				text: "Chunk \(index)",
				entryTime: IntentFixtures.baseTime.addingTimeInterval(
					Double(index)
				)
			)
		}
		try store.context.save()
		let fetches = RegisterFetchRecorder()
		store.search = SwiftDataRegisterSearch(
			container: store.container,
			fetchObserver: { fetches.record($0) }
		)
		let counting = CountingBatchPutStore(base: store)
		let query = RegisterEntityQuery(
			intentService: PutIntentService(
				store: counting,
				access: FakeRegisterBinAccess()
			)
		)
		let requested = Array(ids.reversed())

		let entities = try await query.entities(for: requested)
		#expect(entities.map(\.id) == requested)
		#expect(counting.individualReads.isEmpty)
		#expect(counting.batchRequests.count == 1)
		#expect(counting.batchRequests.first?.ids == requested)

		let batchFetches = fetches.observations.filter {
			$0.purpose == .registerBatch(includingSummaryPayloads: false)
		}
		#expect(batchFetches.count == 3)
		#expect(batchFetches.map(\.resultCount) == [100, 100, 5])
		#expect(
			batchFetches.allSatisfy {
				$0.properties == SwiftDataRegisterSearch.batchSummaryProperties
			}
		)
	}
}

extension EntityQueryTests {
	@Test func fallbackBatchesDiscardRawPayloadsBeforeReturningPreviews()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let payload = try JSONEncoder().encode(
			PasteboardSnapshot.plainText(
				"  résumé\n   " + String(repeating: "x", count: 300)
			)
		)
		let ids = (0..<101).map { _ in UUID() }
		for id in ids {
			try IntentFixtures.saveRegister(
				in: store,
				id: id,
				on: RegisterBinIdentifiers.clipboardHistory,
				kind: .richText,
				text: nil,
				snapshotPayload: payload,
				entryTime: IntentFixtures.baseTime
			)
		}
		let counting = CountingBatchPutStore(base: store)
		let service = PutIntentService(
			store: counting,
			access: FakeRegisterBinAccess()
		)
		let rows = try await service.accessibleRegisters(for: ids)
		#expect(rows.map(\.id) == ids)
		let fallbacks = counting.batchRequests.filter(
			\.includingSummaryPayloads
		)
		#expect(fallbacks.map { $0.ids.count } == [100, 1])
		let expected = "résumé " + String(repeating: "x", count: 153) + "…"
		#expect(
			rows.allSatisfy {
				$0.snapshotPayload == nil && $0.localMetadataPayload == nil
					&& $0.text == expected
			}
		)
	}
}
