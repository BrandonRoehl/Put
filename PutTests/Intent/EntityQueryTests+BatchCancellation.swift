import Foundation
import Testing

@testable import Put

extension EntityQueryTests {
	@Test
	func cancelledBatchLookupThrowsBeforePayloadOrRegisterFetches()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let id = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: id,
			on: RegisterBinIdentifiers.clipboardHistory,
			kind: .richText,
			text: nil,
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot.plainText("Cancelled rich")
			),
			entryTime: IntentFixtures.baseTime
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
		let gate = RegisterLoadGate()
		counting.gatedBatchCallIndex = 0
		counting.batchGate = gate

		let task = Task {
			try await query.entities(for: [id])
		}
		await gate.waitUntilHeld()
		task.cancel()
		await gate.release()

		await #expect(throws: CancellationError.self) {
			_ = try await task.value
		}
		#expect(counting.batchRequests.count == 1)
		#expect(counting.individualReads.isEmpty)
		#expect(fetches.observations.isEmpty)
	}

	@Test
	func suspendedLargeTextBatchKeepsMainActorResponsiveAndBoundsSummary()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let id = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: id,
			on: RegisterBinIdentifiers.clipboardHistory,
			text: "large " + String(repeating: "x", count: 100_000),
			entryTime: IntentFixtures.baseTime
		)
		let counting = CountingBatchPutStore(base: store)
		let query = RegisterEntityQuery(
			intentService: PutIntentService(
				store: counting,
				access: FakeRegisterBinAccess()
			)
		)
		let gate = RegisterLoadGate()
		counting.gatedBatchCallIndex = 0
		counting.batchGate = gate

		let task = Task {
			try await query.entities(for: [id])
		}
		await gate.waitUntilHeld()
		let mainActorResponsive = await MainActor.run { true }
		#expect(mainActorResponsive)
		await gate.release()

		let entities = try await task.value
		let summary = try #require(entities.first?.summary)
		#expect(summary.hasPrefix("large "))
		#expect(summary.hasSuffix("…"))
		#expect(summary.count == 161)
		#expect(!summary.contains("\n"))
		#expect(counting.batchRequests.count == 1)
		#expect(counting.individualReads.isEmpty)
	}
}
