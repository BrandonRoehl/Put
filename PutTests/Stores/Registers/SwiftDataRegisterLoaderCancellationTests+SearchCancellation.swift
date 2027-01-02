import Foundation
import SwiftData
import Testing

@testable import Put

extension SwiftDataRegisterLoaderCancellationTests {
	@Test func cancelledBeforeActorEntrySkipsBackfillAndRegisterReads()
		async throws
	{
		let store = try makeStore()
		let legacyID = UUID()
		let snapshot = PasteboardSnapshot.plainText("Legacy Cancelled")
		store.context.insert(
			Register(
				id: legacyID,
				registerBinID: historyID,
				kindRawValue: RegisterKind.text.rawValue,
				text: "Legacy Cancelled",
				snapshotPayload: try JSONEncoder().encode(snapshot),
				searchableText: nil,
				isSyncEligible: true,
				captureTime: base,
				entryTime: base,
				updatedAt: base
			)
		)
		try store.context.save()
		let register = try saveText("Visible", time: 2, in: store)
		let checker = CancellingFileReferenceChecker()
		let recorder = PresentationBuilderRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: checker,
			makePresentation: recorder.build
		)

		let summaryGate = RegisterLoadGate()
		let summaryTask = Task {
			await summaryGate.hold()
			return try await loader.summaries(
				onRegisterBin: historyID,
				matching: ""
			)
		}
		await summaryGate.waitUntilHeld()
		summaryTask.cancel()
		await summaryGate.release()
		await #expect(throws: CancellationError.self) {
			_ = try await summaryTask.value
		}

		let batchGate = RegisterLoadGate()
		let batchTask = Task {
			await batchGate.hold()
			return try await loader.loadRegisters(ids: [register.id])
		}
		await batchGate.waitUntilHeld()
		batchTask.cancel()
		await batchGate.release()
		await #expect(throws: CancellationError.self) {
			_ = try await batchTask.value
		}

		#expect(try store.fetchRegister(id: legacyID)?.searchableText == nil)
		#expect(checker.callCount == 0)
		#expect(recorder.callCount == 0)
	}

	@Test func cancelledBetweenSummaryIdentityAndSearchFetchesSkipsSecondFetch()
		async throws
	{
		let store = try makeStore()
		_ = try saveText("Needle One", time: 3, in: store)
		_ = try saveText("Needle Two", time: 2, in: store)
		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fetchObserver: { observation in
				fetches.record(observation)
				if case .summaries(let query) = observation.purpose,
					query == "needle"
				{
					withUnsafeCurrentTask { $0?.cancel() }
				}
			}
		)

		await #expect(throws: CancellationError.self) {
			_ = try await Task {
				try await loader.summaries(
					onRegisterBin: historyID,
					matching: "needle"
				)
			}.value
		}
		let searches = fetches.observations.filter {
			if case .summaries(let query) = $0.purpose {
				return query == "needle"
			}
			return false
		}
		#expect(searches.count == 1)
		#expect(searches.first?.properties == ["id", "entryTime"])
	}

	@Test func cancelledBeforeActorEntrySkipsNonemptySearchAndMigration()
		async throws
	{
		let store = try makeStore()
		let legacyID = UUID()
		let snapshot = PasteboardSnapshot.plainText("Legacy Pending Search")
		store.context.insert(
			Register(
				id: legacyID,
				registerBinID: historyID,
				kindRawValue: RegisterKind.text.rawValue,
				text: "Legacy Pending Search",
				snapshotPayload: try JSONEncoder().encode(snapshot),
				searchableText: nil,
				isSyncEligible: true,
				captureTime: base,
				entryTime: base,
				updatedAt: base
			)
		)
		try store.context.save()
		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fetchObserver: { fetches.record($0) }
		)
		let gate = RegisterLoadGate()
		let searchTask = Task {
			await gate.hold()
			return try await loader.summaries(
				onRegisterBin: historyID,
				matching: "pending"
			)
		}
		await gate.waitUntilHeld()
		searchTask.cancel()
		await gate.release()
		await #expect(throws: CancellationError.self) {
			_ = try await searchTask.value
		}
		#expect(fetches.observations.isEmpty)
		#expect(try store.fetchRegister(id: legacyID)?.searchableText == nil)
	}
}
