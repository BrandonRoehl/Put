import Foundation
import Testing

@testable import Put

extension EntityQueryTests {
	@Test
	func batchPayloadReadIsBoundedToSummaryFallbackRowsAndSkipsImagePayload()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let history = RegisterBinIdentifiers.clipboardHistory
		let textID = UUID()
		let richID = UUID()
		let filesID = UUID()
		let imageID = UUID()
		let largeID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: textID,
			on: history,
			text: "Plain text",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(1)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: richID,
			on: history,
			kind: .richText,
			text: nil,
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot.plainText("Rich fallback")
			),
			entryTime: IntentFixtures.baseTime.addingTimeInterval(2)
		)
		let metadata = LocalRegisterMetadata(
			storageMode: .reference,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "Report.pdf",
					originalPath: "/tmp/Report.pdf",
					kind: .securityScopedBookmark(Data("bookmark".utf8))
				)
			]
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: filesID,
			on: history,
			kind: .files,
			text: nil,
			localMetadataPayload: try JSONEncoder().encode(metadata),
			isSyncEligible: false,
			entryTime: IntentFixtures.baseTime.addingTimeInterval(3)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: imageID,
			on: history,
			kind: .image,
			text: nil,
			snapshotPayload: Data(repeating: 0x89, count: 4_096),
			localPayload: Data(repeating: 0x89, count: 64_000),
			isSyncEligible: false,
			entryTime: IntentFixtures.baseTime.addingTimeInterval(4)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: largeID,
			on: history,
			text: "large " + String(repeating: "x", count: 100_000),
			entryTime: IntentFixtures.baseTime.addingTimeInterval(5)
		)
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
		let input = [imageID, richID, textID, filesID, largeID]

		let entities = try await query.entities(for: input)
		try #require(
			entities.count == input.count,
			"got \(entities.map(\.id)) expected \(input)"
		)
		#expect(entities.map(\.id) == input)
		#expect(
			entities.map(\.summary).prefix(4) == [
				"Image", "Rich fallback", "Plain text", "Report.pdf",
			]
		)
		let largeSummary = entities[4].summary
		#expect(largeSummary.hasPrefix("large "))
		#expect(largeSummary.hasSuffix("…"))
		#expect(largeSummary.count == 161)
		#expect(counting.individualReads.isEmpty)

		#expect(counting.batchRequests.count == 2)
		#expect(counting.batchRequests[0].ids == input)
		#expect(counting.batchRequests[0].includingSummaryPayloads == false)
		#expect(counting.batchRequests[1].ids == [richID, filesID])
		#expect(counting.batchRequests[1].includingSummaryPayloads == true)

		let summaryFetches = fetches.observations.filter {
			$0.purpose == .registerBatch(includingSummaryPayloads: false)
		}
		let payloadFetches = fetches.observations.filter {
			$0.purpose == .registerBatch(includingSummaryPayloads: true)
		}
		#expect(summaryFetches.count == 1)
		#expect(summaryFetches.first?.resultCount == input.count)
		#expect(
			summaryFetches.first?.properties
				== SwiftDataRegisterSearch.batchSummaryProperties
		)
		#expect(payloadFetches.count == 1)
		#expect(payloadFetches.first?.resultCount == 2)
		#expect(
			payloadFetches.first?.properties
				== SwiftDataRegisterSearch.batchPayloadProperties
		)
		#expect(
			payloadFetches.first?.properties?.contains("localPayload") == false
		)
	}
}
